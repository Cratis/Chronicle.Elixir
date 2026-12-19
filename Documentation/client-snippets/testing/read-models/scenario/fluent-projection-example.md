```elixir
defmodule MyApp.Events.TestingReadModelScenarioFluentProductCreated do
  use Cratis.Chronicle.Events.EventType, id: "testing-read-model-scenario-fluent-product-created"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.TestingReadModelScenarioFluentStockAdjusted do
  use Cratis.Chronicle.Events.EventType, id: "testing-read-model-scenario-fluent-stock-adjusted"

  schema do
    field :new_stock, :integer
  end
end

defmodule MyApp.ReadModels.TestingReadModelScenarioFluentProductView do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    TestingReadModelScenarioFluentProductCreated,
    TestingReadModelScenarioFluentStockAdjusted
  }

  schema do
    field :name, :string
    field :stock, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(TestingReadModelScenarioFluentProductCreated)
    |> from(TestingReadModelScenarioFluentStockAdjusted, set: [stock: :new_stock])
  end
end

defmodule MyApp.TestingReadModelScenarioFluentProjectionTest do
  alias MyApp.Events.{
    TestingReadModelScenarioFluentProductCreated,
    TestingReadModelScenarioFluentStockAdjusted
  }

  alias MyApp.ReadModels.TestingReadModelScenarioFluentProductView

  use Cratis.Chronicle.Testing.ReadModelScenario,
    event_types: [
      TestingReadModelScenarioFluentProductCreated,
      TestingReadModelScenarioFluentStockAdjusted
    ]

  test "adjusting stock preserves the product name", %{scenario: scenario} do
    product_id = "product-1"

    given_events(scenario, product_id, [
      %TestingReadModelScenarioFluentProductCreated{name: "Widget"},
      %TestingReadModelScenarioFluentStockAdjusted{new_stock: 100}
    ])

    assert %{name: "Widget", stock: 100} =
             read_model(scenario, TestingReadModelScenarioFluentProductView, product_id)
  end
end
```
