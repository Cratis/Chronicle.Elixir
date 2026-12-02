# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.SchemaTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Schemas.JsonSchemaGenerator
  alias Cratis.Chronicle.Serialization

  defmodule OrderId do
    use Cratis.Chronicle.Concept, type: :uuid
  end

  defmodule Line do
    use Cratis.Chronicle.Schema

    schema do
      field :sku, :string
      field :quantity, :integer
    end
  end

  defmodule OrderPlaced do
    use Cratis.Chronicle.Events.EventType

    schema do
      field :order_id, OrderId
      field :customer, :string, pii: "Customer name"
      field :total, :float
      field :lines, {:list, Line}
      field :labels, {:map, :integer}
      field :placed_at, :datetime
      field :status, :string, default: "new"
    end
  end

  test "gives each field its type's default unless one is given" do
    assert %OrderPlaced{
             order_id: %OrderId{},
             customer: "",
             total: 0.0,
             lines: [],
             labels: %{},
             placed_at: nil,
             status: "new"
           } = %OrderPlaced{}
  end

  test "describes declared types and pii in the JSON schema, without needing defaults" do
    schema = OrderPlaced |> JsonSchemaGenerator.generate(key_transform: :camel) |> Jason.decode!()
    properties = schema["properties"]

    assert properties["lines"]["items"]["properties"]["quantity"] == %{"type" => "number"}
    assert properties["labels"]["additionalProperties"] == %{"type" => "number"}
    assert [%{"metadataType" => "PII"}] = properties["customer"]["compliance"]
  end

  test "decodes stored values back into the declared types" do
    json =
      ~s({"orderId":"a1","lines":[{"sku":"x","quantity":2.0}],"labels":{"a":1.0},"placedAt":"2026-01-01T00:00:00Z"})

    decoded = Serialization.decode(OrderPlaced, json)

    assert decoded.order_id == %OrderId{value: "a1"}
    assert decoded.lines == [%Line{sku: "x", quantity: 2}]
    assert decoded.labels == %{"a" => 1}
    assert decoded.placed_at == ~U[2026-01-01 00:00:00Z]
  end

  defmodule Article do
    use Cratis.Chronicle.Schema

    schema do
      field :status, {:enum, [:draft, :published]}
    end
  end

  test "decodes an enum field back to its atom, and only to one of its values" do
    assert Serialization.decode(Article, ~s({"status":"published"})).status == :published
    assert Serialization.decode(Article, ~s({"status":"deleted"})).status == "deleted"
    assert Serialization.to_json(%Article{status: :draft}) == ~s({"status":"draft"})
  end

  test "refuses an event type without a schema" do
    assert_raise CompileError, ~r/declares its fields with schema do/, fn ->
      defmodule NoSchema do
        use Cratis.Chronicle.Events.EventType
        defstruct [:name]
      end
    end
  end

  test "refuses the removed types: option" do
    assert_raise CompileError, ~r/types: option was removed/, fn ->
      defmodule WithTypes do
        use Cratis.Chronicle.ReadModels.ReadModel, types: [name: :string]
      end
    end
  end

  test "refuses a type it does not know" do
    assert_raise ArgumentError, ~r/is not a schema type/, fn ->
      defmodule UnknownType do
        use Cratis.Chronicle.Schema

        schema do
          field :name, :text
        end
      end
    end
  end
end
