```elixir
defmodule ReactorSideEffectsSourceIdBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-source-id-book-reserved"

  schema do
    field :isbn, :string
    field :warehouse_id, :string
  end
end

defmodule ReactorSideEffectsSourceIdStockDecreased do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-source-id-stock-decreased"

  schema do
    field :isbn, :string
    field :quantity, :integer
  end
end

defmodule ReactorSideEffectsSourceIdWarehouseReactor do
  use Cratis.Chronicle.Reactors.Reactor, once_only: true

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsSourceIdBookReserved
  alias ReactorSideEffectsSourceIdStockDecreased

  @impl true
  def handle(%ReactorSideEffectsSourceIdBookReserved{} = event, _context) do
    {:ok,
     %EventForEventSourceId{
       event_source_id: event.warehouse_id,
       event: %ReactorSideEffectsSourceIdStockDecreased{isbn: event.isbn, quantity: 1}
     }}
  end
end
```
