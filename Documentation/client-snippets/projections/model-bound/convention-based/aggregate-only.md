```elixir title="Aggregating an event does not map its other properties"
defmodule MyApp.Events.AggOnlyArrangementSet do
  use Cratis.Chronicle.Events.EventType, id: "agg-only-arrangement-set-v1"

  schema do
    field :location, :string
  end
end

defmodule MyApp.Events.AggOnlyCandidateSubmitted do
  use Cratis.Chronicle.Events.EventType, id: "agg-only-candidate-submitted-v1"

  schema do
    field :name, :string
    field :location, :string
  end
end

defmodule MyApp.ReadModels.AggOnlyAssignmentSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{AggOnlyArrangementSet, AggOnlyCandidateSubmitted}

  schema do
    field :location, :string
    field :candidate_count, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(AggOnlyArrangementSet)
    |> from(AggOnlyCandidateSubmitted, count: :candidate_count)
  end

  # AggOnlyCandidateSubmitted is subscribed only to be counted, so its own
  # `location` field is never mapped over the value set from
  # AggOnlyArrangementSet.
end
```
