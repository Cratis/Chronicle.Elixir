```elixir
defmodule MyApp.Events.NotRewindableUserAction do
  use Cratis.Chronicle.Events.EventType, id: "not-rewindable-user-action"

  schema do
    field :action, :string
  end
end

defmodule MyApp.ReadModels.NotRewindableAuditLogEntry do
  use Cratis.Chronicle.ReadModels.ReadModel, not_rewindable: true

  schema do
    field :id, :string
    field :action, :string
    field :processed_at, :string
    field :occurred_at, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from_every(set: [processed_at: :occurred])
    |> from(MyApp.Events.NotRewindableUserAction,
      set: [id: :event_source_id, action: :action, occurred_at: :occurred]
    )
  end
end
```
