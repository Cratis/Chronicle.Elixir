# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Events.EventSchemaRegistrationTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Events.{EventTypes, Migrators}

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

  defmodule Order do
    use Cratis.Chronicle.Events.EventType, id: "order", generation: 2

    schema do
      field :order_note, :string, default: nil
      field :shipped_at, :date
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

  defmodule OrderV1 do
    use Cratis.Chronicle.Events.EventType, generation_for: Order, generation: 1

    schema do
      field :order_note, :string, default: nil
      field :confirmed, :boolean, default: false
    end
  end

  defmodule ProtectedFields do
    use Cratis.Chronicle.Events.EventType, id: "protected-defaults"

    schema do
      field :personal, :string, pii: true, default: "placeholder"
      field :confidential, :string, encrypted: true, default: "placeholder"
    end
  end

  defmodule Unencodable do
    use Cratis.Chronicle.Events.EventType, id: "unencodable-default"

    schema do
      field :range, :string, default: {1, 2}
      field :text, :string, default: <<255>>
      field :currency, :string, default: "NOK"
    end
  end

  test "registers nullable property declarations and explicit wire defaults for every generation" do
    registration = EventTypes.build_registration([Order, OrderV1], "store", Migrators.new([]))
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
        "unit" => %{"type" => "number", "format" => "?"}
      }
    }

    assert Jason.decode!(v2."Schema")["properties"] == %{
             "orderNote" => %{"type" => "string", "format" => "?"},
             "shippedAt" => %{"type" => "string", "format" => "?"},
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

  test "does not let a default without a JSON form stop registration" do
    registration = EventTypes.build_registration([Unencodable], "store", Migrators.new([]))
    assert [generation] = registration."Generations"
    assert generation."PropertyDefaults" == %{"/properties/currency" => ~s("NOK")}
  end

  test "preserves protected fields and sends proposals for kernel validation" do
    registration = EventTypes.build_registration([ProtectedFields], "store", Migrators.new([]))
    assert [generation] = registration."Generations"
    properties = Jason.decode!(generation."Schema")["properties"]

    assert properties["personal"]["compliance"] != []
    assert properties["confidential"]["security"] != []

    assert generation."PropertyDefaults" == %{
             "/properties/personal" => ~s("placeholder"),
             "/properties/confidential" => ~s("placeholder")
           }
  end
end
