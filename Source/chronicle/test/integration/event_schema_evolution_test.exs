# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Integration.EventSchemaEvolutionTest do
  use ExUnit.Case, async: false

  @moduletag :integration

  alias Cratis.Chronicle.{Client, Compliance, WireResult}
  alias Cratis.Chronicle.Connections.Connection
  alias Cratis.Chronicle.Contracts.EventTypes, as: Contracts
  alias Cratis.Chronicle.Events.{Constraints, EventTypes, Migrators}
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.Schemas.JsonSchemaGenerator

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
      field :currency, :string, default: "USD"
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

  defmodule RecipientRegistered do
    use Cratis.Chronicle.Events.EventType, id: "ese-recipient-registered"

    schema do
      field :city, :string, default: nil
      field :full_name, :string, default: nil, pii: true
      field :nicknames, {:list, :string}, default: nil, pii: true
      field :door_code, :string, default: nil, encrypted: true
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

  test "SDK registration preserves a recorded default that differs from the local default", %{
    channel: channel,
    store: store
  } do
    assert :ok = EventTypes.register(channel, store, [OrderPlaced])
    assert :ok = EventLog.append("order-1", %OrderPlaced{order_id: "one"}, @client_opts)

    # Add the property through the raw registration RPC so the kernel records the default.
    schema =
      ~s({"type":"object","properties":{"orderId":{"type":"string"},) <>
        ~s("note":{"type":"string","format":"?"},"currency":{"type":"string","default":"NOK"}}})

    assert :ok = register_raw_schema(channel, store, OrderPlacedWithDetails, schema)
    assert %{"orderId" => "one", "currency" => "NOK"} = stored_content("order-1")

    assert %OrderPlacedWithDetails{currency: "USD"} = struct(OrderPlacedWithDetails)
    assert :ok = EventTypes.register(channel, store, [OrderPlacedWithDetails])
    assert %{"orderId" => "one", "currency" => "NOK"} = stored_content("order-1")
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

    assert :ok = register_raw_schema(channel, store, ShipmentScheduled, legacy_schema)
    assert :ok = append_content("before-missing", %{})
    assert %{"confirmed" => false, "parcelCount" => 0} == stored_content("before-missing")
    assert_refused("before", marked ++ unmarked)

    assert :ok = EventTypes.register(channel, store, [ShipmentScheduled])
    assert :ok = append_content("after-missing", %{})
    assert stored_content("after-missing") == stored_content("before-missing")
    assert_refused("after", unmarked)
    after_null = assert_stored_nulls("after-null", marked)

    assert :ok = register_raw_schema(channel, store, ShipmentScheduled, legacy_schema)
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

  test "protected values stay protected when their fields become nullable", %{
    channel: channel,
    store: store
  } do
    recipient = %RecipientRegistered{
      city: "Oslo",
      full_name: "Ada Berg",
      nicknames: ["Addie"],
      door_code: "4711"
    }

    readable = %{
      "city" => "Oslo",
      "fullName" => "Ada Berg",
      "nicknames" => ["Addie"],
      "doorCode" => "4711"
    }

    unmarked = JsonSchemaGenerator.generate(RecipientRegistered, key_transform: :camel)
    refute unmarked =~ ~s("format":"?")
    assert :ok = register_raw_schema(channel, store, RecipientRegistered, unmarked)
    assert :ok = EventLog.append("before", recipient, @client_opts)

    assert :ok = EventTypes.register(channel, store, [RecipientRegistered])
    assert :ok = EventLog.append("after", recipient, @client_opts)
    assert :ok = EventLog.append("missing", %RecipientRegistered{}, @client_opts)

    assert readable == stored_content("before")
    assert readable == stored_content("after")
    assert Map.new(readable, fn {key, _} -> {key, nil} end) == stored_content("missing")

    # Personal data stored under the subject's key becomes unreadable when the key is deleted.
    # Encrypted fields use another key, which this operation leaves in place.
    for source <- ["before", "after"] do
      assert :ok = Compliance.delete_encryption_key(source, @client_opts)

      assert %{"city" => "Oslo", "fullName" => "", "nicknames" => [], "doorCode" => "4711"} ==
               stored_content(source)
    end
  end

  defp register_raw_schema(channel, store, module, schema) do
    registration = EventTypes.build_registration([module], store, Migrators.new([]))
    [generation] = registration."Generations"
    raw = %{registration | Schema: schema, Generations: [%{generation | Schema: schema}]}
    request = struct(Contracts.RegisterEventTypesRequest, EventStore: store, Types: [raw])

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
