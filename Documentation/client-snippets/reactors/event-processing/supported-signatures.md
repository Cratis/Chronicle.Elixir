```elixir
defmodule ReactorSupportedSignaturesOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reactor-supported-signatures-order-placed"

  schema do
    field :order_id, :string
  end
end

defmodule ReactorSupportedSignaturesReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias ReactorSupportedSignaturesOrderPlaced

  # Every reactor handler has exactly this one shape: the event, then the
  # context map. There is no family of overloads to choose between —
  # dispatch always matches on the event's struct type via @handles.
  @impl true
  def handle(%ReactorSupportedSignaturesOrderPlaced{} = event, context) do
    process(event.order_id, Map.get(context, :occurred))

    :ok
  end

  defp process(_order_id, _occurred), do: :ok
end
```
