```elixir title="Map context fields with FromAll"
defmodule MyApp.Events.AccountTouchedDeclarativeAll do
  use Cratis.Chronicle.Events.EventType, id: "account-touched-declarative-all-v1"

  schema do
    field :reason, :string
  end
end

defmodule MyApp.ReadModels.AccountAuditDeclarativeAll do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :last_updated, :string
    field :last_event_sequence, :string
    field :last_correlation_id, :string
  end
end

defmodule MyApp.Projections.AccountAuditDeclarativeAllProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.AccountAuditDeclarativeAll

  alias MyApp.Events.AccountTouchedDeclarativeAll

  from AccountTouchedDeclarativeAll

  from_every set: [
    last_updated: :occurred,
    last_event_sequence: "$context.sequenceNumber",
    last_correlation_id: "$context.correlationId"
  ]
end
```
