```elixir title="Combine from_every with event-specific mappings"
defmodule MyApp.Events.OrderCreatedDeclarativeAll do
  use Cratis.Chronicle.Events.EventType, id: "order-created-declarative-all"

  schema do
    field :order_number, :string
  end
end

defmodule MyApp.Events.OrderShippedDeclarativeAll do
  use Cratis.Chronicle.Events.EventType, id: "order-shipped-declarative-all"

  schema do
    field :tracking_number, :string
  end
end

defmodule MyApp.ReadModels.OrderDeclarativeAll do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :order_number, :string
    field :status, :string
    field :last_modified, :string
  end
end

defmodule MyApp.Projections.OrderDeclarativeAllProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.OrderDeclarativeAll

  alias MyApp.Events.{OrderCreatedDeclarativeAll, OrderShippedDeclarativeAll}

  # Elixir's from_every excludes child-projection events by default — the
  # same default FromAll uses in .NET.
  @impl true
  def define(projection) do
    projection
    |> from_every(set: [last_modified: :occurred])
    |> from(OrderCreatedDeclarativeAll,
      set: [
        order_number: :order_number,
        status: "$value(Placed)"
      ]
    )
    |> from(OrderShippedDeclarativeAll, set: [status: "$value(Shipped)"])
  end
end
```
