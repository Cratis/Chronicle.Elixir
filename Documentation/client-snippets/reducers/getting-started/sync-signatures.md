```elixir
defmodule ReducersSyncSignaturesMetricRecorded do
  use Cratis.Chronicle.Events.EventType, id: "reducers-sync-signatures-metric-recorded"

  schema do
    field :value, :string
  end
end

defmodule ReducersSyncSignaturesStats do
  defstruct total: 0
end

defmodule ReducersSyncSignaturesReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: ReducersSyncSignaturesStats

  alias ReducersSyncSignaturesMetricRecorded

  # Every reducer has this one shape: the event, the current state, then the
  # context map — there is no family of overloads to choose between.
  @impl true
  def reduce(%ReducersSyncSignaturesMetricRecorded{} = event, current, _context) do
    total = if current, do: current.total, else: 0
    %ReducersSyncSignaturesStats{total: total + event.value}
  end
end
```
