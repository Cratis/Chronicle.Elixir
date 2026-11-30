```elixir title="Map the event source id"
defmodule MyApp.Events.AccountOpenedDeclarativeEvery do
  use Cratis.Chronicle.Events.EventType, id: "account-opened-declarative-every-v1"

  schema do
    field :owner_name, :string
  end
end

defmodule MyApp.ReadModels.AccountSummaryDeclarativeEvery do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :account_id, :string
    field :owner_name, :string
  end
end

defmodule MyApp.Projections.AccountSummaryDeclarativeEveryProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.AccountSummaryDeclarativeEvery

  alias MyApp.Events.AccountOpenedDeclarativeEvery

  @impl true
  def define(projection) do
    projection
    |> from(AccountOpenedDeclarativeEvery, set: [owner_name: :owner_name])
    |> from_every(set: [account_id: :event_source_id])
  end
end
```
