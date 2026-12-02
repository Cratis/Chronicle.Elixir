```elixir
defmodule MyApp.Events.ReplayLifecycleOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "replay-lifecycle-order-placed"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Reactors.ReplayAwareNotifier do
  use Cratis.Chronicle.Reactors.Reactor

  require Logger

  alias MyApp.Events.ReplayLifecycleOrderPlaced

  @impl true
  def handle(%ReplayLifecycleOrderPlaced{}, _context), do: :ok

  @impl true
  def on_replay_begin, do: Logger.info("Replay starting")

  @impl true
  def on_replay_end, do: Logger.info("Replay finished")
end
```
