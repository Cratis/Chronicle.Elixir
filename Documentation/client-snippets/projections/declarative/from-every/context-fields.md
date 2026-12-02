```elixir title="Map multiple context fields"
defmodule MyApp.Events.AccountTouchedDeclarativeEvery do
  use Cratis.Chronicle.Events.EventType, id: "account-touched-declarative-every-v1"

  schema do
    field :reason, :string
  end
end

defmodule MyApp.ReadModels.AccountAuditDeclarativeEvery do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :last_updated, :string
    field :last_event_sequence, :string
    field :last_correlation_id, :string
  end
end

defmodule MyApp.Projections.AccountAuditDeclarativeEveryProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.AccountAuditDeclarativeEvery

  alias MyApp.Events.AccountTouchedDeclarativeEvery

  @impl true
  def define(projection) do
    projection
    |> from(AccountTouchedDeclarativeEvery)
    |> from_every(
      set: [
        last_updated: :occurred,
        last_event_sequence: "$context.sequenceNumber",
        last_correlation_id: "$context.correlationId"
      ]
    )
  end
end
```
