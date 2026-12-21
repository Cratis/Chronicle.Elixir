```elixir
defmodule MyApp.Events.AccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "account-opened"

  schema do
    field :owner, :string
    field :initial_balance, :integer
  end
end

defmodule MyApp.Events.DepositMade do
  use Cratis.Chronicle.Events.EventType, id: "deposit-made"

  schema do
    field :amount, :integer
  end
end

defmodule MyApp.Events.WithdrawalMade do
  use Cratis.Chronicle.Events.EventType, id: "withdrawal-made"

  schema do
    field :amount, :integer
  end
end
```
