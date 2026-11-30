```elixir
defmodule MyApp.Events.UserChangedEveryMultiple do
  use Cratis.Chronicle.Events.EventType, id: "user-changed-every-multiple"

  schema do
    field :name, :string
  end
end

defmodule MyApp.ReadModels.UserAuditEveryMultiple do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :name, :string
    field :last_updated, :string
    field :subject_id, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.UserChangedEveryMultiple, set: [name: :name])
    |> from_every(set: [last_updated: :occurred])
    |> from_every(set: [subject_id: :event_source_id])
  end

  # Every declaration contributes - they are merged, not replaced.
end
```
