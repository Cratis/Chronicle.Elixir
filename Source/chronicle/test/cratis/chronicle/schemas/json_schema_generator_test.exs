# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Schemas.JsonSchemaGeneratorTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Schemas.JsonSchemaGenerator

  defmodule PlainEvent do
    use Cratis.Chronicle.Events.EventType, id: "plain-event"

    schema do
      field :first_name, :string
      field :age, :integer
      field :active, :boolean
    end
  end

  defmodule PiiEvent do
    use Cratis.Chronicle.Events.EventType, id: "pii-event"

    schema do
      field :customer_id, :string, default: nil
      field :email, :string, default: nil, pii: "Customer email address"
      field :full_name, :string, default: nil, pii: true
    end
  end

  defmodule PiiReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :id, :string
      field :email, :string, pii: "Personal email"
      field :total_orders, :integer
      field :last_order_at, :datetime
    end
  end

  defmodule PersonNameConcept do
    use Cratis.Chronicle.Concept, type: :string
    pii("Legal name of the data subject")
  end

  defmodule AgeConcept do
    use Cratis.Chronicle.Concept, type: :integer
  end

  defmodule AddressValueObject do
    defstruct street: %PersonNameConcept{}, postal_code: ""
  end

  defmodule EmployeeRegisteredWithConcept do
    use Cratis.Chronicle.Events.EventType, id: "employee-registered-with-concept"

    schema do
      field :name, PersonNameConcept, default: %PersonNameConcept{}
      field :age, AgeConcept, default: %AgeConcept{}
      field :department, :string
      field :home_address, AddressValueObject, default: %AddressValueObject{}
      field :aliases, {:list, PersonNameConcept}
    end
  end

  defmodule EmployeeWithConcept do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :id, :string
      field :name, PersonNameConcept, default: %PersonNameConcept{}
      field :department, :string
    end
  end

  defmodule RedundantlyAnnotatedEvent do
    use Cratis.Chronicle.Events.EventType, id: "redundantly-annotated-event"

    schema do
      field :name, PersonNameConcept,
        default: %PersonNameConcept{},
        pii: "declared again at the property level"
    end
  end

  describe "generate/2" do
    test "produces an object schema with camelCase keys for events" do
      schema =
        PlainEvent |> JsonSchemaGenerator.generate(key_transform: :camel) |> Jason.decode!()

      assert schema["type"] == "object"
      assert Map.has_key?(schema["properties"], "firstName")
      assert schema["properties"]["age"] == %{"type" => "number"}
      assert schema["properties"]["active"] == %{"type" => "boolean"}
      assert schema["properties"]["firstName"] == %{"type" => "string"}
    end

    test "keeps the read model schema unchanged for nullable fields" do
      assert JsonSchemaGenerator.generate(PiiReadModel, key_transform: :identity) ==
               ~s({"properties":{"email":{"compliance":[{"details":"Personal email","metadataType":"PII"}],"type":"string"},"id":{"type":"string"},"last_order_at":{"type":"string"},"total_orders":{"type":"number"}},"type":"object"})
    end

    test "embeds PII compliance metadata on adorned event properties" do
      schema = PiiEvent |> JsonSchemaGenerator.generate(key_transform: :camel) |> Jason.decode!()

      assert schema["properties"]["email"]["compliance"] == [
               %{
                 "metadataType" => "PII",
                 "details" => "Customer email address"
               }
             ]

      assert schema["properties"]["fullName"]["compliance"] == [
               %{"metadataType" => "PII", "details" => ""}
             ]
    end

    test "leaves non-PII properties without compliance metadata" do
      schema = PiiEvent |> JsonSchemaGenerator.generate(key_transform: :camel) |> Jason.decode!()

      refute Map.has_key?(schema["properties"]["customerId"], "compliance")
    end

    test "embeds PII compliance metadata on adorned read model properties" do
      schema =
        PiiReadModel |> JsonSchemaGenerator.generate(key_transform: :identity) |> Jason.decode!()

      assert schema["properties"]["email"]["compliance"] == [
               %{
                 "metadataType" => "PII",
                 "details" => "Personal email"
               }
             ]
    end

    test "resolves PII from a concept type on an event schema" do
      schema =
        EmployeeRegisteredWithConcept
        |> JsonSchemaGenerator.generate(key_transform: :camel)
        |> Jason.decode!()

      assert schema["properties"]["name"] == %{
               "type" => "string",
               "compliance" => [
                 %{"metadataType" => "PII", "details" => "Legal name of the data subject"}
               ]
             }
    end

    test "resolves PII from a concept type on a read model schema" do
      schema =
        EmployeeWithConcept
        |> JsonSchemaGenerator.generate(key_transform: :identity)
        |> Jason.decode!()

      assert schema["properties"]["name"] == %{
               "type" => "string",
               "compliance" => [
                 %{"metadataType" => "PII", "details" => "Legal name of the data subject"}
               ]
             }
    end

    test "leaves a concept field without pii/0,1 free of compliance metadata" do
      schema =
        EmployeeRegisteredWithConcept
        |> JsonSchemaGenerator.generate(key_transform: :camel)
        |> Jason.decode!()

      refute Map.has_key?(schema["properties"]["age"], "compliance")
      assert schema["properties"]["age"] == %{"type" => "number"}
    end

    test "describes a concept field as its wrapped value, not the wrapper struct" do
      schema =
        EmployeeRegisteredWithConcept
        |> JsonSchemaGenerator.generate(key_transform: :camel)
        |> Jason.decode!()

      refute Map.has_key?(schema["properties"]["name"], "properties")
      assert schema["properties"]["name"]["type"] == "string"
    end

    test "descends into a plain nested struct to find PII on a leaf" do
      schema =
        EmployeeRegisteredWithConcept
        |> JsonSchemaGenerator.generate(key_transform: :camel)
        |> Jason.decode!()

      address_schema = schema["properties"]["homeAddress"]
      assert address_schema["type"] == "object"
      refute Map.has_key?(address_schema, "compliance")

      assert address_schema["properties"]["street"]["compliance"] == [
               %{"metadataType" => "PII", "details" => "Legal name of the data subject"}
             ]

      refute Map.has_key?(address_schema["properties"]["postalCode"], "compliance")
    end

    test "carries compliance metadata on the items schema for a list of PII concepts" do
      schema =
        EmployeeRegisteredWithConcept
        |> JsonSchemaGenerator.generate(key_transform: :camel)
        |> Jason.decode!()

      aliases_schema = schema["properties"]["aliases"]
      assert aliases_schema["type"] == "array"
      refute Map.has_key?(aliases_schema, "compliance")

      assert aliases_schema["items"]["compliance"] == [
               %{"metadataType" => "PII", "details" => "Legal name of the data subject"}
             ]
    end

    test "de-duplicates compliance metadata reached through more than one path" do
      schema =
        RedundantlyAnnotatedEvent
        |> JsonSchemaGenerator.generate(key_transform: :camel)
        |> Jason.decode!()

      assert schema["properties"]["name"]["compliance"] == [
               %{"metadataType" => "PII", "details" => "Legal name of the data subject"}
             ]
    end
  end
end
