```elixir
defmodule MyApp.Events.OrderConfirmationQueued do
  use Cratis.Chronicle.Events.EventType, id: "order-confirmation-queued"

  schema do
    field :customer_id, :string
  end
end

defmodule MyApp.Reactors.OrderNotifier do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.{OrderConfirmationQueued, OrderPlaced}

  @impl true
  def handle(%OrderPlaced{} = event, _context) do
    {:ok, %OrderConfirmationQueued{customer_id: event.customer_id}}
  end
end
```
