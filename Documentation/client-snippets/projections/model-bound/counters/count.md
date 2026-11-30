```elixir
defmodule MyApp.Events.CountersOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "counters-order-placed-v1"

  schema do
  end
end

defmodule MyApp.Events.CountersOrderCancelled do
  use Cratis.Chronicle.Events.EventType, id: "counters-order-cancelled-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.CountersEventMetrics do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{CountersOrderPlaced, CountersOrderCancelled}

  schema do
    field :id, :string
    field :total_orders, :integer
    field :cancelled_orders, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(CountersOrderPlaced,
      set: [id: :event_source_id],
      count: :total_orders
    )
    |> from(CountersOrderCancelled, count: :cancelled_orders)
  end
end
```
