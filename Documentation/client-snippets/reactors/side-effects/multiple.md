```elixir
defmodule ReactorSideEffectsMultipleBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-multiple-book-reserved"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsMultipleStockDecreased do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-multiple-stock-decreased"

  schema do
    field :isbn, :string
    field :quantity, :string
  end
end

defmodule ReactorSideEffectsMultipleStockLow do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-multiple-stock-low"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsMultipleInventoryReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias ReactorSideEffectsMultipleBookReserved
  alias ReactorSideEffectsMultipleStockDecreased
  alias ReactorSideEffectsMultipleStockLow

  # Returning a list of bare event structs appends all of them, atomically,
  # to the triggering event's own event source id.
  @impl true
  def handle(%ReactorSideEffectsMultipleBookReserved{} = event, _context) do
    {:ok,
     [
       %ReactorSideEffectsMultipleStockDecreased{isbn: event.isbn, quantity: 1},
       %ReactorSideEffectsMultipleStockLow{isbn: event.isbn}
     ]}
  end
end
```
