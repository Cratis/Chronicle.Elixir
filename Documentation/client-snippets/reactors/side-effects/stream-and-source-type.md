```elixir
defmodule ReactorSideEffectsTypesBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-types-book-reserved"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsTypesStockDecreased do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-types-stock-decreased"

  schema do
    field :isbn, :string
    field :quantity, :integer
  end
end

defmodule ReactorSideEffectsTypesWarehouseReactor do
  use Cratis.Chronicle.Reactors.Reactor, once_only: true

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsTypesBookReserved
  alias ReactorSideEffectsTypesStockDecreased

  @impl true
  def handle(%ReactorSideEffectsTypesBookReserved{isbn: isbn}, context) do
    {:ok,
     %EventForEventSourceId{
       event_source_id: context.event_source_id,
       event_source_type: "product",
       event_stream_type: "warehouse",
       event: %ReactorSideEffectsTypesStockDecreased{isbn: isbn, quantity: 1}
     }}
  end
end
```
