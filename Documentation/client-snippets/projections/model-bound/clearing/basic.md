```elixir
defmodule MyApp.Events.MbClearingProjectNoted do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-project-noted"

  schema do
    field :note, :string
  end
end

defmodule MyApp.Events.MbClearingProjectNoteCleared do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-project-note-cleared"

  schema do
  end
end

defmodule MyApp.ReadModels.MbClearingProject do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :project_id, :string
    field :note, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbClearingProjectNoted, set: [note: :note])
    |> clear_with(MyApp.Events.MbClearingProjectNoteCleared, [:note])
  end
end
```
