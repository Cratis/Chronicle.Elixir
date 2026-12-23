# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Events.EventSchemaRegistrationTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Contracts.EventTypes.{
    EventTypeGenerationDefinition,
    RegisterEventTypesRequest
  }

  alias Cratis.Chronicle.Contracts.Host.ServerVersionInfo
  alias Cratis.Chronicle.Events.{EventTypes, Migrators}

  defmodule RegistrationChannel do
    def call(_stream, %Google.Protobuf.Empty{}, _next, opts) do
      send(opts[:owner], :version_probe)
      opts[:version_response]
    end

    def call(stream, %RegisterEventTypesRequest{} = request, _next, opts) do
      send(opts[:owner], {:registration, request})
      {:ok, struct(stream.response_mod, IsAuthorized: true)}
    end
  end

  defmodule Currency do
    use Cratis.Chronicle.Concept, type: :string
  end

  defmodule Address do
    use Cratis.Chronicle.Schema

    schema do
      field :city_name, :string, default: "Oslo"
      field :unit, :integer, default: nil
    end
  end

  defmodule OrderPlaced do
    use Cratis.Chronicle.Events.EventType, id: "esr-order-placed", generation: 2

    schema do
      field :order_note, :string, default: nil
      field :shipped_at, :date
      field :labels, {:list, :string}, default: nil
      field :quantity, :integer
      field :currency, Currency, default: %Currency{value: "USD"}
      field :old_currency, Currency, default: nil
      field :status, {:enum, [:pending, :shipped]}, default: :pending
      field :placed_on, :date, default: ~D[2026-01-02]
      field :address, Address
      field :addresses, {:list, Address}
      field :other_addresses, {:map, Address}
      field :"odd~/field_name", :integer, default: 5
    end
  end

  defmodule OrderPlacedV1 do
    use Cratis.Chronicle.Events.EventType, generation_for: OrderPlaced, generation: 1

    schema do
      field :order_note, :string, default: nil
      field :confirmed, :boolean, default: false
    end
  end

  defmodule ContactRecorded do
    use Cratis.Chronicle.Events.EventType, id: "esr-contact-recorded"

    schema do
      field :personal, :string, pii: true, default: "placeholder"
      field :confidential, :string, encrypted: true, default: "placeholder"
    end
  end

  defmodule ParcelsCounted do
    use Cratis.Chronicle.Events.EventType, id: "esr-parcels-counted"

    schema do
      field :n, :integer, default: "bad-default"
    end
  end

  defmodule ShipmentScheduled do
    use Cratis.Chronicle.Events.EventType, id: "esr-shipment-scheduled"

    schema do
      field :approved, :boolean, default: nil
      field :mass, :float, default: nil
      field :parcels, :integer, default: nil
      field :shipment_id, :uuid, default: nil
      field :status, {:enum, [:pending, :shipped]}, default: nil
    end
  end

  test "keeps the previous client's exact schema for nullable numbers, booleans, UUIDs and enums" do
    registration = EventTypes.build_registration([ShipmentScheduled], "store", Migrators.new([]))

    assert registration."Schema" ==
             ~s({"properties":{"approved":{"type":"boolean"},"mass":{"type":"number"},) <>
               ~s("parcels":{"type":"number"},"shipmentId":{"type":"string"},"status":{"type":"string"}},"type":"object"})
  end

  test "direct registration omits proposals for current and historical generations" do
    registration =
      EventTypes.build_registration([OrderPlaced, OrderPlacedV1], "store", Migrators.new([]))

    assert [%{Generation: 1} = historical, %{Generation: 2} = current] =
             registration."Generations"

    for generation <- [historical, current], do: assert_no_proposals(generation)
  end

  if System.get_env("CRATIS_DEFAULT_AWARE_CONTRACTS") == "1" or
       Map.has_key?(struct(EventTypeGenerationDefinition), :PropertyDefaults) do
    test "the omission check rejects a round-tripped property default proposal" do
      path = "/properties/quantity"
      defaults = %{path => Jason.encode!(42)}

      proposal =
        struct!(EventTypeGenerationDefinition,
          Generation: 2,
          Schema: ~s({"type":"object","properties":{"quantity":{"type":"number"}}}),
          PropertyDefaults: defaults,
          PropertiesRequiringDefaults: [path]
        )

      decoded =
        proposal
        |> EventTypeGenerationDefinition.encode()
        |> EventTypeGenerationDefinition.decode()

      assert %{PropertyDefaults: ^defaults, PropertiesRequiringDefaults: [^path]} = decoded
      assert_raise ExUnit.AssertionError, fn -> assert_no_proposals(decoded) end
    end
  end

  test "bulk registration sends nullable schemas without publishing local defaults" do
    response = {:ok, %ServerVersionInfo{Version: "19.226.1"}}
    modules = [OrderPlaced, OrderPlacedV1, ContactRecorded]

    assert :ok = EventTypes.register(channel(response), "store", modules)
    assert_receive {:registration, %RegisterEventTypesRequest{Types: registrations}}

    assert %{"esr-order-placed" => order, "esr-contact-recorded" => contact} =
             Map.new(registrations, &{&1."Type"."Id", &1})

    assert [v1, v2] = order."Generations"
    assert v1."Generation" == 1
    assert v2."Generation" == 2
    assert order."Schema" == v2."Schema"

    assert Jason.decode!(v1."Schema")["properties"] == %{
             "orderNote" => %{"type" => "string", "format" => "?"},
             "confirmed" => %{"type" => "boolean"}
           }

    address_schema = %{
      "type" => "object",
      "properties" => %{
        "cityName" => %{"type" => "string"},
        "unit" => %{"type" => "number"}
      }
    }

    assert Jason.decode!(v2."Schema")["properties"] == %{
             "orderNote" => %{"type" => "string", "format" => "?"},
             "shippedAt" => %{"type" => "string", "format" => "?"},
             "labels" => %{"type" => "array", "items" => %{"type" => "string"}, "format" => "?"},
             "quantity" => %{"type" => "number"},
             "currency" => %{"type" => "string"},
             "oldCurrency" => %{"type" => "string", "format" => "?"},
             "status" => %{"type" => "string"},
             "placedOn" => %{"type" => "string"},
             "address" => Map.put(address_schema, "format", "?"),
             "addresses" => %{"type" => "array", "items" => address_schema},
             "otherAddresses" => %{"type" => "object", "additionalProperties" => address_schema},
             "odd~/fieldName" => %{"type" => "number"}
           }

    assert %OrderPlaced{currency: %Currency{value: "USD"}} = struct(OrderPlaced)
    assert %OrderPlacedV1{confirmed: false} = struct(OrderPlacedV1)

    assert [protected] = contact."Generations"
    properties = Jason.decode!(protected."Schema")["properties"]
    assert %{"compliance" => [_], "type" => "string"} = properties["personal"]
    assert %{"security" => [_], "type" => "string"} = properties["confidential"]

    for generation <- [v1, v2, protected], do: assert_no_proposals(generation)
  end

  test "uses the registering channel's version each time and keeps legacy schemas on unknown versions" do
    for {version, expected_marker} <- [
          {"19.226.0", nil},
          {"19.226.1", "?"},
          {"19.269.0", "?"},
          {"19.9.1000", nil},
          {"19.1000.0", "?"},
          {"19.269.0-rc.1", nil},
          {"", nil},
          {:unimplemented, nil}
        ] do
      response =
        if version == :unimplemented,
          do: {:error, %GRPC.RPCError{status: 12}},
          else: {:ok, %ServerVersionInfo{Version: version}}

      assert :ok = EventTypes.register(channel(response), "store", [OrderPlaced, OrderPlacedV1])
      assert_receive :version_probe
      assert_receive {:registration, %RegisterEventTypesRequest{Types: [registered]}}
      assert registered."Schema" == List.last(registered."Generations")."Schema"

      for generation <- registered."Generations" do
        assert Jason.decode!(generation."Schema")["properties"]["orderNote"]["format"] ==
                 expected_marker

        assert_no_proposals(generation)
      end
    end
  end

  test "registers without querying the version when no field needs a marker" do
    assert :ok = EventTypes.register(channel(nil), "store", [ShipmentScheduled])
    assert_receive {:registration, %RegisterEventTypesRequest{}}
    refute_received :version_probe
  end

  test "registration does not validate a local default as a proposal" do
    assert :ok = EventTypes.register(channel(nil), "store", [ParcelsCounted])

    assert_receive {:registration, %RegisterEventTypesRequest{Types: [registration]}}
    assert [generation] = registration."Generations"
    assert Jason.decode!(generation."Schema")["properties"] == %{"n" => %{"type" => "number"}}
    assert_no_proposals(generation)
  end

  defp assert_no_proposals(generation) do
    baseline =
      struct(EventTypeGenerationDefinition,
        Generation: generation."Generation",
        Schema: generation."Schema"
      )

    assert EventTypeGenerationDefinition.encode(generation) ==
             EventTypeGenerationDefinition.encode(baseline)
  end

  defp channel(version_response) do
    %GRPC.Channel{
      host: "event-schema-registration-test",
      port: 0,
      adapter_payload: %{conn_pid: self()},
      interceptors: [{RegistrationChannel, owner: self(), version_response: version_response}]
    }
  end
end
