```elixir title="AutoMap combined with context mapping"
defmodule MyApp.Events.DecEventContextUserAction do
  use Cratis.Chronicle.Events.EventType, id: "dec-event-context-user-action"

  schema do
    field :user_id, :string
    field :action_type, :string
  end
end

defmodule MyApp.Projections.DecEventContextAuditTrailProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecEventContextAuditEntry

  alias MyApp.Events.DecEventContextUserAction

  @impl true
  def define(projection) do
    projection
    |> from(DecEventContextUserAction,
      set: [
        event_id: "$context.sequenceNumber",
        occurred_at: :occurred,
        correlation_id: "$context.correlationId"
      ]
    )
  end
end
```
