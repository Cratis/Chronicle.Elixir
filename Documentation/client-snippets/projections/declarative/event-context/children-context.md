```elixir
defmodule MyApp.Events.DecEventContextActivityPerformed do
  use Cratis.Chronicle.Events.EventType, id: "dec-event-context-activity-performed"

  schema do
    field :activity_id, :string
    field :activity_type, :string
  end
end

defmodule MyApp.ReadModels.DecEventContextActivityLogEntry do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :activity_id, :string
    field :timestamp, :string
    field :sequence_number, :integer
  end
end

defmodule MyApp.ReadModels.DecEventContextUserWithActivityLog do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :activity_log, {:list, MyApp.ReadModels.DecEventContextActivityLogEntry}
  end
end

defmodule MyApp.Projections.DecEventContextUserActivityLogProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecEventContextUserWithActivityLog

  @impl true
  def define(projection) do
    projection
    |> children(:activity_log, [identified_by: :activity_id], fn activity_log ->
      activity_log
      |> from(MyApp.Events.DecEventContextActivityPerformed,
        key: :activity_id,
        set: [
          activity_id: :activity_id,
          timestamp: :occurred,
          sequence_number: "$eventContext(SequenceNumber)"
        ]
      )
    end)
  end
end
```
