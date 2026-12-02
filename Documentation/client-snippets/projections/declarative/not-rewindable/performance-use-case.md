```elixir
defmodule MyApp.Events.DecNotRewindableApiRequestCompleted do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-api-request-completed"

  schema do
    field :endpoint, :string
    field :status_code, :integer
    field :duration_milliseconds, :integer
  end
end

defmodule MyApp.ReadModels.DecNotRewindablePerformanceMetric do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :timestamp, :string
  end
end

defmodule MyApp.Projections.DecNotRewindablePerformanceMetricProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecNotRewindablePerformanceMetric,
    not_rewindable: true

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.DecNotRewindableApiRequestCompleted, set: [timestamp: :occurred])
  end
end
```
