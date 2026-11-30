```elixir
defmodule ReactorSideEffectsMixedBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-mixed-book-reserved"

  schema do
    field :member_id, :string
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsMixedActivityLogged do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-mixed-activity-logged"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsMixedMemberActivityRecorded do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-mixed-member-activity-recorded"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsMixedReservationReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsMixedBookReserved
  alias ReactorSideEffectsMixedActivityLogged
  alias ReactorSideEffectsMixedMemberActivityRecorded

  # A bare event uses the triggering event's own event source id; an
  # EventForEventSourceId keeps its own explicit target. Mixing both in one
  # list still appends them together as a single transaction.
  @impl true
  def handle(%ReactorSideEffectsMixedBookReserved{} = event, _context) do
    {:ok,
     [
       %ReactorSideEffectsMixedActivityLogged{isbn: event.isbn},
       %EventForEventSourceId{
         event_source_id: event.member_id,
         event: %ReactorSideEffectsMixedMemberActivityRecorded{isbn: event.isbn}
       }
     ]}
  end
end
```
