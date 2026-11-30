```elixir
defmodule BatchAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "batch-account-opened"

  schema do
    field :owner, :string
  end
end

defmodule BatchMoneyDeposited do
  use Cratis.Chronicle.Events.EventType, id: "batch-money-deposited"

  schema do
    field :amount, :integer
  end
end

defmodule BatchMoneyWithdrawn do
  use Cratis.Chronicle.Events.EventType, id: "batch-money-withdrawn"

  schema do
    field :amount, :integer
  end
end

defmodule BatchAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :owner, :string
    field :balance, :integer
  end
end

defmodule BatchAccountReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: BatchAccount

  # Called once per account in a page, with its events and its stored state.
  @observes BatchAccountOpened
  @observes BatchMoneyDeposited
  @observes BatchMoneyWithdrawn
  def fold(events, current, _context) do
    Enum.reduce(events, current, fn
      {%BatchAccountOpened{owner: owner}, _context}, _account ->
        %BatchAccount{owner: owner}

      {%BatchMoneyDeposited{amount: amount}, _context}, account ->
        %{account | balance: account.balance + amount}

      {%BatchMoneyWithdrawn{amount: amount}, _context}, account ->
        %{account | balance: account.balance - amount}
    end)
  end
end
```
