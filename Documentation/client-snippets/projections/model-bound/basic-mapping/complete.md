```elixir title="Complete balance projection"
defmodule MyApp.Events.BankAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "bank-account-opened-v1"

  schema do
    field :account_name, :string
    field :initial_balance, :string
  end
end

defmodule MyApp.Events.BankAccountRenamed do
  use Cratis.Chronicle.Events.EventType, id: "bank-account-renamed-v1"

  schema do
    field :new_name, :string
  end
end

defmodule MyApp.Events.FundsDeposited do
  use Cratis.Chronicle.Events.EventType, id: "funds-deposited-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Events.FundsWithdrawn do
  use Cratis.Chronicle.Events.EventType, id: "funds-withdrawn-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.ReadModels.BankAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{BankAccountOpened, BankAccountRenamed, FundsDeposited, FundsWithdrawn}

  schema do
    field :id, :string
    field :name, :string
    field :balance, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(BankAccountOpened,
      set: [
        id: :event_source_id,
        name: :account_name,
        balance: :initial_balance
      ]
    )
    |> from(BankAccountRenamed, set: [name: :new_name])
    |> from(FundsDeposited, add: [balance: :amount])
    |> from(FundsWithdrawn, subtract: [balance: :amount])
  end
end
```
