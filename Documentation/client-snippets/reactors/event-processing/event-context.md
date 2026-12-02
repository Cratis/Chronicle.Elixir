```elixir
defmodule MyApp.Events.ReactorAccountClosed do
  use Cratis.Chronicle.Events.EventType, id: "reactor-account-closed"

  schema do
    field :account_id, :string
  end
end

defmodule MyApp.Reactors.AuditReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.ReactorAccountClosed

  @impl true
  def handle(%ReactorAccountClosed{} = event, context) do
    write_audit(event.account_id, Map.get(context, :occurred), Map.get(context, :event_source_id))

    :ok
  end

  defp write_audit(_account_id, _occurred, _event_source_id), do: :ok
end
```
