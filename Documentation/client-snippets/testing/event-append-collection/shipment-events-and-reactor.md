```elixir
defmodule MyApp.Events.TestingCollectionOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "testing-collection-order-placed"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Events.TestingCollectionShipmentScheduled do
  use Cratis.Chronicle.Events.EventType, id: "testing-collection-shipment-scheduled"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Reactors.TestingCollectionShipmentReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.{TestingCollectionOrderPlaced, TestingCollectionShipmentScheduled}

  # A bare event in the returned side effect uses the triggering event's own
  # event source id.
  @impl true
  def handle(%TestingCollectionOrderPlaced{} = event, _context),
    do: {:ok, %TestingCollectionShipmentScheduled{order_id: event.order_id}}
end
```
