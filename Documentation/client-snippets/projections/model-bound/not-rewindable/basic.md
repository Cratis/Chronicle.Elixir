```elixir
defmodule MyApp.Events.MbNotRewindableAuditEvent do
  use Cratis.Chronicle.Events.EventType, id: "mb-not-rewindable-audit-event"

  schema do
    field :message, :string
    field :occurred_at, :string
  end
end

defmodule MyApp.ReadModels.MbNotRewindableAuditLog do
  use Cratis.Chronicle.ReadModels.ReadModel, not_rewindable: true

  schema do
    field :id, :string
    field :message, :string
    field :timestamp, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbNotRewindableAuditEvent,
      set: [id: :event_source_id, message: :message, timestamp: :occurred_at]
    )
  end
end
```
