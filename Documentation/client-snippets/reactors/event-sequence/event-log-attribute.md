```elixir
defmodule MyApp.Events.EventSequenceLogOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reactor-event-sequence-log-order-placed"

  schema do
    field :order_id, :uuid
  end
end

defmodule MyApp.Reactors.EventSequenceLocalAuditReactor do
  # Elixir registers this reactor on the event log without an attribute.
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.EventSequenceLogOrderPlaced

  @impl true
  def handle(%EventSequenceLogOrderPlaced{order_id: order_id}, context) do
    write_audit(order_id, context.occurred)
  end

  defp write_audit(_order_id, _occurred), do: :ok
end
```
