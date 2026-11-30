```elixir
defmodule MyApp.Events.ReactorsIndexEmailConfirmed do
  use Cratis.Chronicle.Events.EventType, id: "reactors-index-email-confirmed"

  schema do
    field :email, :string
  end
end

defmodule MyApp.Reactors.ReactorsIndexEmailNotificationsReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.ReactorsIndexEmailConfirmed

  @impl true
  def handle(%ReactorsIndexEmailConfirmed{} = event, context) do
    send_confirmation(event.email, Map.get(context, :occurred))

    :ok
  end

  defp send_confirmation(_email, _occurred), do: :ok
end
```
