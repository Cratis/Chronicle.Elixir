# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Integration.EventSchemaEvolutionTest do
  use ExUnit.Case, async: false

  @moduletag :integration

  alias Cratis.Chronicle.{Client, WireResult}
  alias Cratis.Chronicle.Connections.Connection
  alias Cratis.Chronicle.Contracts.EventTypes, as: Contracts
  alias Cratis.Chronicle.Events.{EventTypes, Migrators}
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
      field :parcel_count, :integer, default: nil
    end
  end

  @client :event_schema_evolution_it_client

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
    assert :ok = EventLog.append("order-1", %OrderPlaced{order_id: "one"}, client: @client)
    assert :ok = EventTypes.register(channel, store, [OrderPlacedWithDetails])

    assert {:ok, [event]} = EventLog.get_for_event_source("order-1", client: @client)
    assert %{"orderId" => "one", "currency" => "NOK"} = content = Jason.decode!(event."Content")
    assert content["note"] == nil

    assert :ok = EventTypes.register(channel, store, [OrderPlaced])
  end

  test "accepts registration with and without nullable markers for the same generation", %{
    channel: channel,
    store: store
  } do
    registration = EventTypes.build_registration([ShipmentScheduled], store, Migrators.new([]))
    [generation] = registration."Generations"

    legacy_schema =
      ~s({"type":"object","properties":{"deliveryNote":{"type":"string"},"parcelCount":{"type":"number"}}})

    legacy_registration = %{
      registration
      | Schema: legacy_schema,
        Generations: [%{generation | Schema: legacy_schema}]
    }

    request =
      struct(Contracts.RegisterEventTypesRequest, EventStore: store, Types: [legacy_registration])

    assert {:ok, response} = Contracts.EventTypes.Stub.register_event_types(channel, request)
    assert {:ok, _} = WireResult.unwrap(response)
    assert :ok = EventTypes.register(channel, store, [ShipmentScheduled])

    assert :ok = EventLog.append("shipment-1", %ShipmentScheduled{}, client: @client)
    assert {:ok, [event]} = EventLog.get_for_event_source("shipment-1", client: @client)
    assert Jason.decode!(event."Content")["parcelCount"] == nil

    assert {:ok, response} = Contracts.EventTypes.Stub.register_event_types(channel, request)
    assert {:ok, _} = WireResult.unwrap(response)
  end
end
