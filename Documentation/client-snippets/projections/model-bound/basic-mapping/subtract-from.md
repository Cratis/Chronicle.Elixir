```elixir title="Subtract from an event"
defmodule MyApp.Events.BalanceAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "balance-account-opened-v1"

  schema do
    field :initial_balance, :string
  end
end

defmodule MyApp.Events.BalanceDepositMade do
  use Cratis.Chronicle.Events.EventType, id: "balance-deposit-made-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Events.BalanceWithdrawalMade do
  use Cratis.Chronicle.Events.EventType, id: "balance-withdrawal-made-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.ReadModels.BalanceAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{BalanceAccountOpened, BalanceDepositMade, BalanceWithdrawalMade}

  schema do
    field :id, :string
    field :balance, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(BalanceAccountOpened,
      set: [
        id: :event_source_id,
        balance: :initial_balance
      ]
    )
    |> from(BalanceDepositMade, add: [balance: :amount])
    |> from(BalanceWithdrawalMade, subtract: [balance: :amount])
  end
end
```
