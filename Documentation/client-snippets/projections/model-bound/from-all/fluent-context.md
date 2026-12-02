```elixir title="Set a property from event context on every event"
defmodule MyApp.Events.InventoryRegisteredFromAll do
  use Cratis.Chronicle.Events.EventType, id: "inventory-registered-from-all-v1"

  schema do
    field :product_name, :string
  end
end

defmodule MyApp.Events.InventoryAdjustedFromAll do
  use Cratis.Chronicle.Events.EventType, id: "inventory-adjusted-from-all-v1"

  schema do
    field :quantity, :string
  end
end

defmodule MyApp.ReadModels.InventoryStatusFromAll do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{InventoryAdjustedFromAll, InventoryRegisteredFromAll}

  schema do
    field :id, :string
    field :product_name, :string
    field :last_updated, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(InventoryRegisteredFromAll, set: [id: :event_source_id, product_name: :product_name])
    |> from(InventoryAdjustedFromAll)
    |> from_every(set: [last_updated: :occurred])
  end
end
```
