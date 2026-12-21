```elixir
defmodule PassiveReducersAccountBalance do
  defstruct balance: 0
end

defmodule PassiveReducersHistoricalBalanceService do
  # Chronicle does not observe a passive reducer, so its stored read model stays
  # empty. DecisionReads folds the current state from the account's events.
  def get_balance(account_id) do
    with {:ok, read} <-
           Cratis.Chronicle.ReadModels.DecisionReads.get_detached(PassiveReducersAccountBalance, account_id) do
      {:ok, read.instance}
    end
  end
end
```
