# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Events.EventSchemaRegistrationTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Contracts.EventTypes.RegisterEventTypesRequest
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
      field :currency, Currency, default: %Currency{value: "NOK"}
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

  defmodule OrderRouted do
    use Cratis.Chronicle.Events.EventType, id: "esr-order-routed"

    schema do
      field :addresses, {:list, Address}, default: [%Address{unit: "bad-default"}]
    end
  end

  defmodule OrderWeighed do
    use Cratis.Chronicle.Events.EventType, id: "esr-order-weighed"

    schema do
      # Decimal is optional. Serialization sees this struct shape when it is installed.
      field :mass, :float, default: %{__struct__: Decimal, sign: 1, coef: 12345, exp: -5}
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

  test "registers nullable property declarations and explicit wire defaults for every generation" do
    registration =
      EventTypes.build_registration([OrderPlaced, OrderPlacedV1], "store", Migrators.new([]))

    assert [v1, v2] = registration."Generations"
    assert v1."Generation" == 1
    assert v2."Generation" == 2
    assert registration."Schema" == v2."Schema"

    assert Jason.decode!(v1."Schema")["properties"] == %{
             "orderNote" => %{"type" => "string", "format" => "?"},
             "confirmed" => %{"type" => "boolean"}
           }

    assert v1."PropertyDefaults" == %{"/properties/confirmed" => "false"}
    assert v1."PropertiesRequiringDefaults" == []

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

    assert v2."PropertyDefaults" == %{
             "/properties/currency" => ~s("NOK"),
             "/properties/status" => ~s("pending"),
             "/properties/placedOn" => ~s("2026-01-02"),
             "/properties/address/properties/cityName" => ~s("Oslo"),
             "/properties/addresses/items/properties/cityName" => ~s("Oslo"),
             "/properties/otherAddresses/additionalProperties/properties/cityName" => ~s("Oslo"),
             "/properties/odd~0~1fieldName" => "5"
           }

    assert v2."PropertiesRequiringDefaults" == []
  end

  test "uses the registering channel's version each time and keeps legacy schemas on unknown versions" do
    for {version, expected_marker} <- [
          {"19.226.0", nil},
          {"19.226.1", "?"},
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
      end

      assert List.last(registered."Generations")."PropertyDefaults"["/properties/currency"] ==
               ~s("NOK")
    end
  end

  test "registers without querying the version when no field needs a marker" do
    assert :ok = EventTypes.register(channel(nil), "store", [ShipmentScheduled])
    assert_receive {:registration, %RegisterEventTypesRequest{}}
    refute_received :version_probe
  end

  for {module, pointer, expected_type, guidance} <- [
        {ParcelsCounted, "/properties/n", ":integer", nil},
        {OrderRouted, "/properties/addresses/items/properties/unit", ":integer", nil},
        {OrderWeighed, "/properties/mass", ":float",
         "use a number for :float or a decimal string"}
      ] do
    test "refuses invalid defaults in #{inspect(module)} without reporting the value" do
      assert {:error, error} = EventTypes.register(channel(nil), "store", [unquote(module)])
      message = Exception.message(error)
      assert message =~ inspect(unquote(module))
      assert message =~ unquote(pointer)
      assert message =~ unquote(expected_type)
      assert_guidance(message, unquote(guidance))
      refute message =~ "bad-default"
      refute message =~ "12345"
      refute_received {:registration, _}
      refute_received :version_probe
    end
  end

  test "preserves protected fields and sends proposals for kernel validation" do
    registration = EventTypes.build_registration([ContactRecorded], "store", Migrators.new([]))
    assert [generation] = registration."Generations"
    properties = Jason.decode!(generation."Schema")["properties"]

    assert properties["personal"]["compliance"] != []
    assert properties["confidential"]["security"] != []

    assert generation."PropertyDefaults" == %{
             "/properties/personal" => ~s("placeholder"),
             "/properties/confidential" => ~s("placeholder")
           }
  end

  defp assert_guidance(_message, nil), do: :ok
  defp assert_guidance(message, expected), do: assert(message =~ expected)

  defp channel(version_response) do
    %GRPC.Channel{
      host: "event-schema-registration-test",
      port: 0,
      adapter_payload: %{conn_pid: self()},
      interceptors: [{RegistrationChannel, owner: self(), version_response: version_response}]
    }
  end
end
