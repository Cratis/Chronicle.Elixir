```elixir
defmodule ReactorSideEffectsSpecificBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-specific-book-reserved"

  schema do
    field :member_id, :string
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsSpecificMemberActivityRecorded do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-specific-member-activity-recorded"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsSpecificReservationReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsSpecificBookReserved
  alias ReactorSideEffectsSpecificMemberActivityRecorded

  # MemberActivityRecorded is a fact about the member, not the book that
  # triggered the reactor — pick the target event source id explicitly by
  # returning an EventForEventSourceId instead of a bare event.
  @impl true
  def handle(%ReactorSideEffectsSpecificBookReserved{} = event, _context) do
    {:ok,
     %EventForEventSourceId{
       event_source_id: event.member_id,
       event: %ReactorSideEffectsSpecificMemberActivityRecorded{isbn: event.isbn}
     }}
  end
end
```
