```elixir title="Track audit metadata from every event"
defmodule MyApp.Events.AuditableInventoryChangedForEvery do
  use Cratis.Chronicle.Events.EventType, id: "auditable-inventory-changed-for-every-v1"

  schema do
    field :reason, :string
  end
end

defmodule MyApp.ReadModels.AuditableInventoryStatusFromEvery do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.AuditableInventoryChangedForEvery

  schema do
    field :id, :string
    field :last_modified, :string
    field :last_event_sequence, :string
    field :last_correlation_id, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(AuditableInventoryChangedForEvery, set: [id: :event_source_id])
    |> from_every(
      set: [
        last_modified: :occurred,
        last_event_sequence: "$context.sequenceNumber",
        last_correlation_id: "$context.correlationId"
      ]
    )
  end
end
```
