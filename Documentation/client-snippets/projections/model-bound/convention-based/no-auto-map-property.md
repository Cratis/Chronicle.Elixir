```elixir
defmodule MyApp.Events.NoAutoMapWorkArrangementSet do
  use Cratis.Chronicle.Events.EventType, id: "no-auto-map-work-arrangement-set"

  schema do
    field :location, :string
    field :work_mode, :integer
  end
end

defmodule MyApp.Events.NoAutoMapCandidateSubmitted do
  use Cratis.Chronicle.Events.EventType, id: "no-auto-map-candidate-submitted"

  schema do
    field :name, :string
    field :location, :string
  end
end

defmodule MyApp.ReadModels.NoAutoMapAssignmentSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :location, :string
    field :candidate_name, :string
  end

  @impl true
  def define(projection) do
    projection
    |> no_auto_map([:location])
    |> from(MyApp.Events.NoAutoMapWorkArrangementSet,
      set: [id: :event_source_id, location: :location]
    )
    |> from(MyApp.Events.NoAutoMapCandidateSubmitted, set: [candidate_name: :name])
  end
end
```
