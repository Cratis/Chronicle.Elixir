```elixir title="Map event source id with FromAll"
defmodule MyApp.Events.AccountOpenedDeclarativeAll do
  use Cratis.Chronicle.Events.EventType, id: "account-opened-declarative-all-v1"

  schema do
    field :owner_name, :string
  end
end

defmodule MyApp.ReadModels.AccountSummaryDeclarativeAll do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :account_id, :string
    field :owner_name, :string
  end
end

defmodule MyApp.Projections.AccountSummaryDeclarativeAllProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.AccountSummaryDeclarativeAll

  alias MyApp.Events.AccountOpenedDeclarativeAll

  @impl true
  def define(projection) do
    projection
    |> from(AccountOpenedDeclarativeAll)
    |> from_every(set: [account_id: :event_source_id])
  end
end
```
