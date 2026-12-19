```elixir
defmodule MyApp.Events.AccountFlagged do
  use Cratis.Chronicle.Events.EventType, id: "read-model-reactor-account-flagged"

  schema do
    field :account_id, :string
  end
end

defmodule MyApp.Reactors.AccountReviewer do
  use Cratis.Chronicle.ReadModels.Reactor, model: MyApp.ReadModels.Account

  require Logger

  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.AccountFlagged
  alias MyApp.ReadModels.Account

  @impl true
  def on_modified(%Account{id: account_id}, _changeset) do
    # Elixir read-model reactors append side effects explicitly.
    case EventLog.append(account_id, %AccountFlagged{account_id: account_id}) do
      :ok -> :ok
      {:error, _reason} -> Logger.error("Could not append AccountFlagged")
    end
  end

  def on_modified(nil, _changeset), do: :ok
end
```
