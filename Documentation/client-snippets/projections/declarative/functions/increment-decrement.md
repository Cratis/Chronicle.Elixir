```elixir title="Increment/decrement functions"
defmodule MyApp.Events.DecFunctionsItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-item-added"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.DecFunctionsItemRemoved do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-item-removed"

  schema do
    field :name, :string
  end
end

defmodule MyApp.ReadModels.DecFunctionsInventory do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :quantity, :integer
  end
end

defmodule MyApp.Projections.DecFunctionsInventoryProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecFunctionsInventory

  alias MyApp.Events.{DecFunctionsItemAdded, DecFunctionsItemRemoved}

  @impl true
  def define(projection) do
    projection
    |> from(DecFunctionsItemAdded, add: [quantity: 1])
    |> from(DecFunctionsItemRemoved, subtract: [quantity: 1])
  end
end
```
