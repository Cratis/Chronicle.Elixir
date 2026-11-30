```elixir
defmodule MyApp.Events.ConcurrencyMoneyDeposited do
  use Cratis.Chronicle.Events.EventType, id: "concurrency-money-deposited"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Events.ConcurrencyMoneyWithdrawn do
  use Cratis.Chronicle.Events.EventType, id: "concurrency-money-withdrawn"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.ConcurrencyAccountTransactionService do
  alias Cratis.Chronicle.Events.ConcurrencyScope
  alias MyApp.Events.{ConcurrencyMoneyDeposited, ConcurrencyMoneyWithdrawn}

  def process_transaction(account_id, amount) do
    # Pipe-able builder helpers compose a scope step by step.
    scope =
      15
      |> ConcurrencyScope.new()
      |> ConcurrencyScope.with_event_source()
      |> ConcurrencyScope.with_event_stream_type("Transactions")
      |> ConcurrencyScope.with_event_types([ConcurrencyMoneyDeposited, ConcurrencyMoneyWithdrawn])

    Cratis.Chronicle.append(account_id, %ConcurrencyMoneyDeposited{amount: amount},
      concurrency_scope: scope
    )
  end
end
```
