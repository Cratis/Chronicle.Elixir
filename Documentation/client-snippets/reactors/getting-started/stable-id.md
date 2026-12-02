```elixir
defmodule MyApp.Reactors.NamedOrderNotificationsReactor do
  use Cratis.Chronicle.Reactors.Reactor, id: "order-notifications"

  alias MyApp.Events.ReactorOrderPlaced

  @impl true
  def handle(%ReactorOrderPlaced{}, _context), do: :ok
end
```
