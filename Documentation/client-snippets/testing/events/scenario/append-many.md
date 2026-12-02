```elixir
defmodule MyApp.Events.TestingScenarioManyItemAddedToCart do
  use Cratis.Chronicle.Events.EventType, id: "testing-scenario-many-item-added-to-cart"

  schema do
    field :item_id, :string
  end
end

defmodule MyApp.Events.TestingScenarioManyItemQuantityAdjusted do
  use Cratis.Chronicle.Events.EventType, id: "testing-scenario-many-item-quantity-adjusted"

  schema do
    field :item_id, :string
    field :quantity, :string
  end
end

defmodule MyApp.TestingScenarioAppendManyTest do
  use Cratis.Chronicle.Testing.Case,
    event_types: [MyApp.Events.TestingScenarioManyItemAddedToCart, MyApp.Events.TestingScenarioManyItemQuantityAdjusted]

  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.{TestingScenarioManyItemAddedToCart, TestingScenarioManyItemQuantityAdjusted}

  test "several events are appended atomically", %{chronicle: client} do
    cart_id = "cart-#{System.unique_integer([:positive])}"

    {:ok, result} =
      EventLog.append_many_with_result(
        cart_id,
        [
          %TestingScenarioManyItemAddedToCart{item_id: "item-1"},
          %TestingScenarioManyItemAddedToCart{item_id: "item-2"},
          %TestingScenarioManyItemQuantityAdjusted{item_id: "item-1", quantity: 3}
        ],
        client: client
      )

    assert result.success?
    assert result.sequence_numbers == [0, 1, 2]
  end
end
```
