```elixir
defmodule MyApp.AccountService do
  alias MyApp.Events.WithdrawalMade

  def withdraw(account_id, amount) do
    case Cratis.Chronicle.append(account_id, %WithdrawalMade{amount: amount}) do
      :ok ->
        :ok

      {:error, _reason} = error ->
        # Decide whether to retry or surface a conflict to the caller.
        error
    end
  end
end
```
