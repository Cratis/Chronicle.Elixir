```elixir
defmodule MyApp.Events.FilterByStreamTypeShipmentSent do
  use Cratis.Chronicle.Events.EventType, id: "filter-by-stream-type-shipment-sent"

  schema do
    field :shipping_cost_cents, :integer
  end
end

defmodule MyApp.ReadModels.FilterByStreamTypeShippingTotals do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :shipping_cost_cents, :integer
  end
end

defmodule MyApp.Reducers.FilterByStreamTypeShippingTotals do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.FilterByStreamTypeShippingTotals

  alias MyApp.Events.FilterByStreamTypeShipmentSent
  alias MyApp.ReadModels.FilterByStreamTypeShippingTotals

  # Filter inside the reducer; the kernel still delivers other stream types.
  @impl true
  def reduce(%FilterByStreamTypeShipmentSent{shipping_cost_cents: cost}, current, %{
        event_stream_type: "shipping"
      }) do
    total = current || %FilterByStreamTypeShippingTotals{}
    %{total | shipping_cost_cents: total.shipping_cost_cents + cost}
  end

  def reduce(%FilterByStreamTypeShipmentSent{}, current, _context), do: current
end

defmodule MyApp.FilterByStreamTypeShipping do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.FilterByStreamTypeShipmentSent

  def send_shipment(order_id, shipping_cost_cents) do
    EventLog.append(order_id, %FilterByStreamTypeShipmentSent{shipping_cost_cents: shipping_cost_cents},
      event_stream_type: "shipping"
    )
  end
end
```
