```elixir
defmodule MyApp.Events.DecNotRewindableOrderReceived do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-order-received"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Events.DecNotRewindableOrderProcessing do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-order-processing"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Events.DecNotRewindableOrderCompleted do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-order-completed"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.ReadModels.DecNotRewindableOrderStatus do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :status, :string
    field :last_updated_at, :string
  end
end

defmodule MyApp.Projections.DecNotRewindableRealTimeOrderStatusProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecNotRewindableOrderStatus,
    not_rewindable: true,
    event_sequence: "order-processing",
    passive: true

  @impl true
  def define(projection) do
    projection
    |> from_every(set: [last_updated_at: :occurred])
    |> from(MyApp.Events.DecNotRewindableOrderReceived, set: [status: "$value(RECEIVED)"])
    |> from(MyApp.Events.DecNotRewindableOrderProcessing, set: [status: "$value(PROCESSING)"])
    |> from(MyApp.Events.DecNotRewindableOrderCompleted, set: [status: "$value(COMPLETED)"])
  end
end
```
