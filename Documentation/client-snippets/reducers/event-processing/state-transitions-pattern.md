```elixir
defmodule EventProcessingOrderCreatedForStatus do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-order-created-for-status"

  schema do
    field :order_id, :string
  end
end

defmodule EventProcessingOrderPaid do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-order-paid"

  schema do
    field :order_id, :string
  end
end

defmodule EventProcessingOrderShipped do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-order-shipped"

  schema do
    field :order_id, :string
  end
end

defmodule EventProcessingOrderDelivered do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-order-delivered"

  schema do
    field :order_id, :string
  end
end

defmodule EventProcessingOrderCancelled do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-order-cancelled"

  schema do
    field :order_id, :string
  end
end

defmodule EventProcessingOrderStatus do
  defstruct [:state, :last_updated]
end

defmodule EventProcessingOrderStatusReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: EventProcessingOrderStatus

  alias EventProcessingOrderCreatedForStatus
  alias EventProcessingOrderPaid
  alias EventProcessingOrderShipped
  alias EventProcessingOrderDelivered
  alias EventProcessingOrderCancelled

  @impl true
  def reduce(%EventProcessingOrderCreatedForStatus{}, _current, context),
    do: %EventProcessingOrderStatus{state: "created", last_updated: Map.get(context, :occurred)}

  def reduce(%EventProcessingOrderPaid{}, _current, context),
    do: %EventProcessingOrderStatus{state: "paid", last_updated: Map.get(context, :occurred)}

  def reduce(%EventProcessingOrderShipped{}, _current, context),
    do: %EventProcessingOrderStatus{state: "shipped", last_updated: Map.get(context, :occurred)}

  def reduce(%EventProcessingOrderDelivered{}, _current, context),
    do: %EventProcessingOrderStatus{state: "delivered", last_updated: Map.get(context, :occurred)}

  def reduce(%EventProcessingOrderCancelled{}, _current, context),
    do: %EventProcessingOrderStatus{state: "cancelled", last_updated: Map.get(context, :occurred)}
end
```
