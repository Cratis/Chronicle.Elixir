```elixir title="Update an audit timestamp from every event"
defmodule MyApp.Events.InventoryProductRegisteredForEvery do
  use Cratis.Chronicle.Events.EventType, id: "inventory-product-registered-for-every-v1"

  schema do
    field :product_name, :string
  end
end

defmodule MyApp.Events.InventoryItemsAdjustedForEvery do
  use Cratis.Chronicle.Events.EventType, id: "inventory-items-adjusted-for-every-v1"

  schema do
    field :quantity, :string
  end
end

defmodule MyApp.ReadModels.InventoryStatusFromEvery do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{InventoryItemsAdjustedForEvery, InventoryProductRegisteredForEvery}

  schema do
    field :id, :string
    field :product_name, :string
    field :last_updated, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(InventoryProductRegisteredForEvery,
      set: [
        id: :event_source_id,
        product_name: :product_name
      ]
    )
    |> from(InventoryItemsAdjustedForEvery)
    |> from_every(set: [last_updated: :occurred])
  end
end
```
