```elixir
defmodule ReactorSideEffectsFanOutBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-fan-out-book-reserved"

  schema do
    field :member_id, :string
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsFanOutMemberActivityRecorded do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-fan-out-member-activity-recorded"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsFanOutStockDecreased do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-fan-out-stock-decreased"

  schema do
    field :isbn, :string
    field :quantity, :string
  end
end

defmodule ReactorSideEffectsFanOutReservationReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsFanOutBookReserved
  alias ReactorSideEffectsFanOutMemberActivityRecorded
  alias ReactorSideEffectsFanOutStockDecreased

  # A reservation ripples to two different event sources — the member gains
  # activity, and the book loses stock. Returning a list of
  # EventForEventSourceId appends them together as one atomic transaction.
  @impl true
  def handle(%ReactorSideEffectsFanOutBookReserved{} = event, _context) do
    {:ok,
     [
       %EventForEventSourceId{
         event_source_id: event.member_id,
         event: %ReactorSideEffectsFanOutMemberActivityRecorded{isbn: event.isbn}
       },
       %EventForEventSourceId{
         event_source_id: event.isbn,
         event: %ReactorSideEffectsFanOutStockDecreased{isbn: event.isbn, quantity: 1}
       }
     ]}
  end
end
```
