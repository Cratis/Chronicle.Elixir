```elixir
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

defmodule MyApp.ReadModels.AccountBalance do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :balance, :integer
    field :last_updated, :string
  end
end

defmodule MyApp.Reducers.AccountBalanceReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.AccountBalance

  alias MyApp.Events.{DepositMade, WithdrawalMade}
  alias MyApp.ReadModels.AccountBalance

  @impl true
  def reduce(%DepositMade{} = event, current, context) do
    %AccountBalance{balance: balance(current) + event.amount, last_updated: context.occurred}
  end

  def reduce(%WithdrawalMade{} = event, current, context) do
    %AccountBalance{balance: balance(current) - event.amount, last_updated: context.occurred}
  end

  defp balance(nil), do: 0
  defp balance(%AccountBalance{balance: balance}), do: balance || 0
end
```
