```elixir
defmodule MyApp.Events.GettingStateInventoryAdjusted do
  use Cratis.Chronicle.Events.EventType, id: "getting-state-inventory-adjusted"

  schema do
    field :sku, :string
    field :delta, :integer
  end
end

defmodule MyApp.Events.GettingStateInventoryReserved do
  use Cratis.Chronicle.Events.EventType, id: "getting-state-inventory-reserved"

  schema do
    field :sku, :string
    field :quantity, :integer
  end
end

defmodule MyApp.GettingStateInventoryCheckpoint do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.{GettingStateInventoryAdjusted, GettingStateInventoryReserved}

  def capture_for(inventory_id) do
    # Scopes the tail to this event source and these event types.
    EventLog.get_tail_sequence_number(inventory_id,
      event_types: [GettingStateInventoryAdjusted, GettingStateInventoryReserved]
    )
  end
end
```
