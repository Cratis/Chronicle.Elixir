```elixir title="Declarative FromAll with a dynamic dictionary key"
defmodule MyApp.Events.UserRegisteredForEventCounts do
  use Cratis.Chronicle.Events.EventType, id: "user-registered-for-event-counts-v1"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.OrderPlacedForEventCounts do
  use Cratis.Chronicle.Events.EventType, id: "order-placed-for-event-counts-v1"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.ReadModels.EventTypeCountsReadModel do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :event_count_by_type, :string
  end
end

defmodule MyApp.Projections.EventTypeCountsProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.EventTypeCountsReadModel

  @impl true
  def define(projection) do
    projection
    |> from_every(increment: [event_count_by_type: {:event_context, :type}])
  end
end
```
