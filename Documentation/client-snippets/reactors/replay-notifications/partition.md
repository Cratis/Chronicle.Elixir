```elixir
defmodule MyApp.Events.PartitionNotifiedOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "partition-notified-order-placed"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Reactors.PartitionNotifiedOrderReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.PartitionNotifiedOrderPlaced

  @impl true
  def handle(%PartitionNotifiedOrderPlaced{}, _context), do: :ok

  # The partition is the event source id being replayed.
  @impl true
  def on_partition_replay_begin(_partition), do: :ok

  @impl true
  def on_partition_replay_end(_partition), do: :ok
end
```
