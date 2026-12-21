```elixir
defmodule MyApp.Reactors.AccountAuditor do
  use Cratis.Chronicle.ReadModels.Reactor, model: MyApp.ReadModels.Account

  alias MyApp.ReadModels.Account

  @impl true
  def on_modified(%Account{id: account_id}, changeset) do
    # These are application-owned GenServers, started separately and registered by name.
    :ok =
      GenServer.call(
        MyApp.AccountAuditLog,
        {:record, account_id, changeset.event_sequence_number}
      )

    :ok = GenServer.call(MyApp.AccountNotifications, {:notify, account_id})
  end

  def on_modified(nil, _changeset), do: :ok
end
```
