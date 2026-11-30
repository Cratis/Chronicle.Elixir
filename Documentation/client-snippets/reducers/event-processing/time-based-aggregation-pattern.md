```elixir
defmodule EventProcessingHourlyMetricRecorded do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-hourly-metric-recorded"

  schema do
    field :value, :string
  end
end

defmodule EventProcessingHourlyMetrics do
  defstruct metrics_by_hour: %{}
end

defmodule EventProcessingHourlyMetricsReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: EventProcessingHourlyMetrics

  alias EventProcessingHourlyMetricRecorded

  @impl true
  def reduce(%EventProcessingHourlyMetricRecorded{} = event, current, context) do
    metrics_by_hour = if current, do: current.metrics_by_hour, else: %{}
    {:ok, occurred, _} = DateTime.from_iso8601(Map.get(context, :occurred))

    updated = Map.update(metrics_by_hour, occurred.hour, event.value, &(&1 + event.value))

    %EventProcessingHourlyMetrics{metrics_by_hour: updated}
  end
end
```
