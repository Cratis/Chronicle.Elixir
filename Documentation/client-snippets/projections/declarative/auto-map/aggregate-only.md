```elixir title="Aggregating an event does not map its other properties"
defmodule MyApp.Events.DeclAggArrangementSet do
  use Cratis.Chronicle.Events.EventType, id: "decl-agg-arrangement-set-v1"

  schema do
    field :location, :string
  end
end

defmodule MyApp.Events.DeclAggCandidateSubmitted do
  use Cratis.Chronicle.Events.EventType, id: "decl-agg-candidate-submitted-v1"

  schema do
    field :name, :string
    field :location, :string
  end
end

defmodule MyApp.ReadModels.DeclAggAssignmentSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :location, :string
    field :candidate_count, :integer
  end
end

defmodule MyApp.Projections.DeclAggAssignmentProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DeclAggAssignmentSummary

  alias MyApp.Events.{DeclAggArrangementSet, DeclAggCandidateSubmitted}

  @impl true
  def define(projection) do
    projection
    |> from(DeclAggArrangementSet)
    |> from(DeclAggCandidateSubmitted, count: :candidate_count)
  end

  # DeclAggCandidateSubmitted is subscribed only to be counted, so its own
  # `location` field is never mapped over the value set from
  # DeclAggArrangementSet.
end
```
