```elixir
defmodule MyApp.Events.PricingOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reactor-dependencies-order-placed"

  schema do
    field :total, :integer
  end
end

defmodule MyApp.ReadModels.PricingOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.PricingOrderPlaced

  from_event PricingOrderPlaced

  schema do
    field :id, :string, set_from_event_source_id: PricingOrderPlaced
    field :total, :integer
  end
end

defmodule MyApp.Reactors.OrderShippingReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.ReadModels
  alias MyApp.Events.PricingOrderPlaced
  alias MyApp.ReadModels.PricingOrder

  @impl true
  def handle(%PricingOrderPlaced{}, context) do
    # Fetch the read model and call application-owned services explicitly.
    with {:ok, %PricingOrder{} = order} <-
           ReadModels.get(PricingOrder, context.event_source_id, namespace: context.namespace),
         {:ok, price} <- GenServer.call(MyApp.Pricing, {:price_for, order}) do
      GenServer.call(MyApp.Shipping, {:schedule, order, price})
    else
      {:ok, nil} -> {:error, :order_not_found}
      {:error, _reason} = error -> error
    end
  end
end
```
