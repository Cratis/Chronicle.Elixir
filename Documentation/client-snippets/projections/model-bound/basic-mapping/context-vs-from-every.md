```elixir title="Specific context vs every event"
defmodule MyApp.Events.OrderPlacedForLifecycle do
  use Cratis.Chronicle.Events.EventType, id: "order-placed-for-lifecycle-v1"

  schema do
    field :customer_name, :string
  end
end

defmodule MyApp.Events.OrderShippedForLifecycle do
  use Cratis.Chronicle.Events.EventType, id: "order-shipped-for-lifecycle-v1"

  schema do
    field :tracking_number, :string
  end
end

defmodule MyApp.ReadModels.OrderLifecycle do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{OrderPlacedForLifecycle, OrderShippedForLifecycle}

  schema do
    field :id, :string
    field :placed_at, :string
    field :shipped_at, :string
    field :last_modified, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(OrderPlacedForLifecycle,
      set: [
        id: :event_source_id,
        placed_at: :occurred
      ]
    )
    |> from(OrderShippedForLifecycle, set: [shipped_at: :occurred])
    |> from_every(set: [last_modified: :occurred])
  end
end
```
