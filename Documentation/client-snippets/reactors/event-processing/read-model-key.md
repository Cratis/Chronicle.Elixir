```elixir
defmodule MyApp.Events.ReactorOrderLineOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reactor-order-line-order-placed"

  schema do
    field :customer_id, :string
  end
end

defmodule MyApp.Events.ReactorOrderLineAdded do
  use Cratis.Chronicle.Events.EventType, id: "reactor-order-line-added"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.ReadModels.ReactorOrder do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ReactorOrderLineOrderPlaced

  from_event ReactorOrderLineOrderPlaced

  schema do
    field :id, :string, set_from_event_source_id: ReactorOrderLineOrderPlaced
    field :customer_id, :string
  end
end

defmodule MyApp.Reactors.OrderLineProcessingReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.ReadModels
  alias MyApp.Events.ReactorOrderLineAdded
  alias MyApp.ReadModels.ReactorOrder

  @impl true
  def handle(%ReactorOrderLineAdded{order_id: order_id}, context) do
    # The event source is the line; the order key is in the event itself.
    case ReadModels.get(ReactorOrder, order_id, namespace: context.namespace) do
      {:ok, %ReactorOrder{} = order} -> process_line(order)
      {:ok, nil} -> {:error, :order_not_found}
      {:error, _reason} = error -> error
    end
  end

  defp process_line(_order), do: :ok
end
```
