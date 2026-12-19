```elixir
defmodule MyApp.EventSourceIdCustomerId do
  use Cratis.Chronicle.Concept, type: :uuid, event_source_id: true
end

defmodule MyApp.Events.EventSourceIdOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "event-source-id-order-placed"

  schema do
    field :customer_id, MyApp.EventSourceIdCustomerId
    field :total_cents, :integer
  end
end

defmodule MyApp.EventSourceIdOrderService do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.EventSourceIdOrderPlaced
  alias MyApp.EventSourceIdCustomerId

  def place_order(%EventSourceIdCustomerId{value: id} = customer_id, total_cents) do
    # Keep the concept in the event and pass its underlying string as the event source ID.
    EventLog.append(id, %EventSourceIdOrderPlaced{customer_id: customer_id, total_cents: total_cents})
  end
end
```
