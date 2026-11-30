```elixir title="Defaults for fields events do not set"
defmodule MyApp.Events.InitialValuesStockReceived do
  use Cratis.Chronicle.Events.EventType, id: "initial-values-stock-received"

  schema do
    field :quantity, :string
  end
end

defmodule MyApp.Events.InitialValuesStockReserved do
  use Cratis.Chronicle.Events.EventType, id: "initial-values-stock-reserved"

  schema do
    field :quantity, :string
  end
end

defmodule MyApp.ReadModels.InitialValuesInventoryItem do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :current_stock, :integer
    field :reserved_stock, :integer
    field :last_updated, :string
    field :minimum_level, :integer, default: 10
    field :maximum_level, :integer, default: 1000
    field :reorder_point, :integer, default: 20
  end
end

defmodule MyApp.Projections.InitialValuesInventoryProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.InitialValuesInventoryItem

  alias MyApp.Events.{InitialValuesStockReceived, InitialValuesStockReserved}

  @impl true
  def define(projection) do
    projection
    |> from(InitialValuesStockReceived,
      add: [current_stock: :quantity],
      set: [last_updated: :occurred]
    )
    |> from(InitialValuesStockReserved,
      add: [reserved_stock: :quantity],
      set: [last_updated: :occurred]
    )
  end
end
```
