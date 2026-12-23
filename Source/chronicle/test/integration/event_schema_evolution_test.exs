# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Integration.EventSchemaEvolutionTest do
  use ExUnit.Case, async: false

  @moduletag :integration

  alias Cratis.Chronicle.{Client, WireResult}
  alias Cratis.Chronicle.Connections.Connection
  alias Cratis.Chronicle.Contracts.EventTypes, as: Contracts
  alias Cratis.Chronicle.Events.{Constraints, EventTypes, Migrators}
  alias Cratis.Chronicle.EventSequences.EventLog

  defmodule OrderPlaced do
    use Cratis.Chronicle.Events.EventType, id: "ese-order-placed"

    schema do
      field :order_id, :string
    end
  end

  defmodule OrderPlacedWithDetails do
    use Cratis.Chronicle.Events.EventType, id: "ese-order-placed"

    schema do
      field :order_id, :string
      field :note, :string, default: nil
      field :currency, :string, default: "NOK"
    end
  end

  defmodule ShipmentScheduled do
    use Cratis.Chronicle.Events.EventType, id: "ese-shipment-scheduled"

    schema do
      field :delivery_note, :string, default: nil
      field :labels, {:list, :string}, default: nil
      field :routing, :map, default: nil
      field :ship_on, :date
      field :parcel_count, :integer, default: nil
      field :confirmed, :boolean, default: nil
    end
  end

  defmodule ReferenceAssigned do
    use Cratis.Chronicle.Events.EventType, id: "ese-reference-assigned"

    schema do
      field :reference, :string, default: nil
    end

    unique(:reference, name: "ese-reference", mode: :per_value)
  end

  defmodule RatePublished do
    use Cratis.Chronicle.Events.EventType, id: "ese-rate-published"

    schema do
      field :name, :string
    end
  end

  defmodule RatePublishedWithFraction do
    use Cratis.Chronicle.Events.EventType, id: "ese-rate-published"

    schema do
      field :name, :string
      field :fraction, :float, default: 0.1
    end
  end

  @client :event_schema_evolution_it_client
  @client_opts [client: @client]

  setup do
    prefix = System.get_env("CHRONICLE_INTEGRATION_EVENT_STORE_PREFIX", "ese-elixir")
    store = "#{prefix}-#{System.system_time(:millisecond)}-#{System.unique_integer([:positive])}"

    start_supervised!(
      {Client,
       name: @client,
       connection_string: System.fetch_env!("CHRONICLE_INTEGRATION_CONNECTION_STRING"),
       event_store: store,
       discover: false}
    )

    :ok = Client.await_registration(@client, 60_000)
    {:ok, channel} = Connection.channel(Client.connection_name(@client))
    %{channel: channel, store: store}
  end

  test "adds nullable and defaulted fields in place and keeps earlier clients working", %{
    channel: channel,
    store: store
  } do
    assert :ok = EventTypes.register(channel, store, [OrderPlaced])
    assert :ok = EventLog.append("order-1", %OrderPlaced{order_id: "one"}, @client_opts)
    assert :ok = EventTypes.register(channel, store, [OrderPlacedWithDetails])

    opts = Keyword.merge(@client_opts, decode: true, event_types: [OrderPlacedWithDetails])
    assert {:ok, [decoded]} = EventLog.get_for_event_source("order-1", opts)
    assert %OrderPlacedWithDetails{order_id: "one", currency: "NOK"} = decoded.event
    refute Map.has_key?(decoded.raw, "note")

    assert :ok = EventTypes.register(channel, store, [OrderPlaced])
    assert :ok = EventLog.append("order-2", %OrderPlaced{order_id: "two"}, @client_opts)
    assert %{"currency" => "NOK", "orderId" => "two"} == stored_content("order-2")
  end

  test "accepts explicit nulls only for marked fields and keeps missing values stable across rollback",
       %{
         channel: channel,
         store: store
       } do
    legacy_schema =
      ~s({"properties":{"confirmed":{"type":"boolean"},"deliveryNote":{"type":"string"},) <>
        ~s("labels":{"items":{"type":"string"},"type":"array"},"parcelCount":{"type":"number"},) <>
        ~s("routing":{"type":"object"},"shipOn":{"type":"string"}},"type":"object"})

    marked = ["deliveryNote", "labels", "routing", "shipOn"]
    unmarked = ["confirmed", "parcelCount"]

    assert :ok = register_legacy(channel, store, legacy_schema)
    assert :ok = append_content("before-missing", %{})
    assert %{"confirmed" => false, "parcelCount" => 0} == stored_content("before-missing")
    assert_refused("before", marked ++ unmarked)

    assert :ok = EventTypes.register(channel, store, [ShipmentScheduled])
    assert :ok = append_content("after-missing", %{})
    assert stored_content("after-missing") == stored_content("before-missing")
    assert_refused("after", unmarked)
    after_null = assert_stored_nulls("after-null", marked)

    assert :ok = register_legacy(channel, store, legacy_schema)
    assert :ok = append_content("rollback-missing", %{})

    for source <- ["before-missing", "after-missing", "rollback-missing"] do
      assert %{"confirmed" => false, "parcelCount" => 0} == stored_content(source)
    end

    assert_refused("rollback", unmarked)
    assert assert_stored_nulls("rollback-null", marked) == after_null
    assert stored_content("after-null") == after_null
  end

  test "a null does not claim a unique text value", %{
    channel: channel,
    store: store
  } do
    assert :ok = EventTypes.register(channel, store, [ReferenceAssigned])

    assert :ok =
             Constraints.register(
               channel,
               store,
               Constraints.from_event_types([ReferenceAssigned])
             )

    assert :ok = EventLog.append("first-null", %ReferenceAssigned{}, @client_opts)
    assert :ok = EventLog.append("second-null", %ReferenceAssigned{}, @client_opts)
    assert %{"reference" => nil} == stored_content("second-null")

    # The constraint is active: the same text from a second source is refused.
    assigned = %ReferenceAssigned{reference: "R-1"}
    assert :ok = EventLog.append("first-text", assigned, @client_opts)

    assert {:error, {:constraint_violations, [%{ConstraintName: "ese-reference"}]}} =
             EventLog.append("second-text", assigned, @client_opts)
  end

  @tag :requires_fractional_default_fix
  test "registers the same fractional default twice", %{channel: channel, store: store} do
    assert :ok = EventTypes.register(channel, store, [RatePublished])
    assert :ok = EventTypes.register(channel, store, [RatePublishedWithFraction])
    assert :ok = EventTypes.register(channel, store, [RatePublishedWithFraction])
  end

  defp register_legacy(channel, store, schema) do
    registration = EventTypes.build_registration([ShipmentScheduled], store, Migrators.new([]))
    [generation] = registration."Generations"
    legacy = %{registration | Schema: schema, Generations: [%{generation | Schema: schema}]}
    request = struct(Contracts.RegisterEventTypesRequest, EventStore: store, Types: [legacy])

    with {:ok, response} <- Contracts.EventTypes.Stub.register_event_types(channel, request),
         {:ok, _} <- WireResult.unwrap(response),
         do: :ok
  end

  defp assert_refused(stage, keys) do
    for key <- keys do
      source = "#{stage}-null-#{key}"
      assert {:error, _} = append_content(source, %{key => nil})
      assert {:ok, []} = EventLog.get_for_event_source(source, @client_opts)
    end
  end

  defp assert_stored_nulls(source, keys) do
    assert :ok = append_content(source, Map.new(keys, &{&1, nil}))
    content = stored_content(source)

    for key <- keys do
      assert {:ok, nil} = Map.fetch(content, key)
    end

    opts = Keyword.merge(@client_opts, decode: true, event_types: [ShipmentScheduled])
    assert {:ok, [decoded]} = EventLog.get_for_event_source(source, opts)

    assert %ShipmentScheduled{delivery_note: nil, labels: nil, routing: nil, ship_on: nil} =
             decoded.event

    assert decoded.raw == content
    content
  end

  defp append_content(source, content) do
    # Send the exact JSON an older client would send when a field is absent.
    assert {:ok, event} = EventLog.prepare(%ShipmentScheduled{}, @client_opts)
    EventLog.append_prepared(source, %{event | content: Jason.encode!(content)}, @client_opts)
  end

  defp stored_content(source) do
    assert {:ok, [event]} = EventLog.get_for_event_source(source, @client_opts)
    Jason.decode!(event."Content")
  end
end
