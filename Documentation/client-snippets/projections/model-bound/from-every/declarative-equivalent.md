```elixir title="Declarative projection with every-event metadata"
defmodule MyApp.Events.InventoryRegisteredDeclarativeForEvery do
  use Cratis.Chronicle.Events.EventType, id: "inventory-registered-declarative-for-every-v1"

  schema do
    field :product_name, :string
  end
end

defmodule MyApp.Events.InventoryAdjustedDeclarativeForEvery do
  use Cratis.Chronicle.Events.EventType, id: "inventory-adjusted-declarative-for-every-v1"

  schema do
    field :quantity, :string
  end
end

defmodule MyApp.ReadModels.InventoryStatusDeclarativeFromEvery do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :product_name, :string
    field :last_updated, :string
  end
end

defmodule MyApp.Projections.InventoryStatusDeclarativeProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.InventoryStatusDeclarativeFromEvery

  alias MyApp.Events.{
    InventoryAdjustedDeclarativeForEvery,
    InventoryRegisteredDeclarativeForEvery
  }

  @impl true
  def define(projection) do
    projection
    |> from(InventoryRegisteredDeclarativeForEvery,
      set: [
        id: :event_source_id,
        product_name: :product_name
      ]
    )
    |> from(InventoryAdjustedDeclarativeForEvery)
    |> from_every(set: [last_updated: :occurred])
  end
end
```
