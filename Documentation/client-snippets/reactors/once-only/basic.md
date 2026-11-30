```elixir
defmodule OnceOnlyOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "once-only-order-placed"

  schema do
    field :order_id, :string
  end
end

defmodule OnceOnlyOrderReactor do
  # The handler for OnceOnlyOrderPlaced runs when the event is first processed
  # and is skipped during replay.
  use Cratis.Chronicle.Reactors.Reactor, once_only: [OnceOnlyOrderPlaced]

  @impl true
  def handle(%OnceOnlyOrderPlaced{}, _context) do
    # Send the notification.
    :ok
  end
end
```
