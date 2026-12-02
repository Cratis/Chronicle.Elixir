```elixir title="Add from an event"
defmodule MyApp.Events.AccountOpenedForDeposits do
  use Cratis.Chronicle.Events.EventType, id: "account-opened-for-deposits-v1"

  schema do
    field :initial_balance, :string
  end
end

defmodule MyApp.Events.DepositMadeForBalance do
  use Cratis.Chronicle.Events.EventType, id: "deposit-made-for-balance-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.ReadModels.DepositAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{AccountOpenedForDeposits, DepositMadeForBalance}

  schema do
    field :id, :string
    field :balance, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(AccountOpenedForDeposits,
      set: [
        id: :event_source_id,
        balance: :initial_balance
      ]
    )
    |> from(DepositMadeForBalance, add: [balance: :amount])
  end
end
```
