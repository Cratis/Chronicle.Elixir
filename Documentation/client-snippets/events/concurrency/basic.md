```elixir
defmodule MyApp.Events.ConcurrencyAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "concurrency-account-opened"

  schema do
    field :account_name, :string
  end
end

defmodule MyApp.ConcurrencyBankAccountService do
  alias Cratis.Chronicle.Events.ConcurrencyScope
  alias MyApp.Events.ConcurrencyAccountOpened

  def open_account(account_id, account_name) do
    scope = ConcurrencyScope.for_event_source(42)

    Cratis.Chronicle.append(account_id, %ConcurrencyAccountOpened{account_name: account_name},
      concurrency_scope: scope
    )
  end
end
```
