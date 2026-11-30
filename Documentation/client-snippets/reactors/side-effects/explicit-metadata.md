```elixir
defmodule ReactorSideEffectsExplicitBookReserved do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-explicit-book-reserved"

  schema do
    field :member_id, :string
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsExplicitMemberActivityRecorded do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-explicit-member-activity-recorded"

  schema do
    field :isbn, :string
  end
end

defmodule ReactorSideEffectsExplicitMetadataReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsExplicitBookReserved
  alias ReactorSideEffectsExplicitMemberActivityRecorded

  # An EventForEventSourceId is self-describing: alongside the target event
  # source id it carries the stream type, subject, and every other append
  # option. Set only the fields you need — the rest fall back to defaults.
  @impl true
  def handle(%ReactorSideEffectsExplicitBookReserved{} = event, _context) do
    {:ok,
     %EventForEventSourceId{
       event_source_id: event.member_id,
       event: %ReactorSideEffectsExplicitMemberActivityRecorded{isbn: event.isbn},
       event_stream_type: "members",
       subject: event.member_id
     }}
  end
end
```
