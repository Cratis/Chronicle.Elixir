```elixir
defmodule ReplayAwareOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "replay-aware-order-placed"

  schema do
    field :order_id, :string
  end
end

defmodule ReplayAwareOrderReactor do
  use Cratis.Chronicle.Reactors.Reactor

  # Runs as the event happens.
  @impl true
  def handle(%ReplayAwareOrderPlaced{}, _context), do: :ok

  # Runs instead of handle/2 while the observer is replaying.
  @impl true
  def handle_replay(%ReplayAwareOrderPlaced{}, _context), do: :ok
end
```
