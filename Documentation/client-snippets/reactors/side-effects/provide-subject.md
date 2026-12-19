```elixir
defmodule ReactorSideEffectsSubjectOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-subject-order-placed"

  schema do
    field :user_id, :string
  end
end

defmodule ReactorSideEffectsSubjectOrderRecorded do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-subject-order-recorded"

  schema do
  end
end

defmodule ReactorSideEffectsSubjectOrderReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsSubjectOrderPlaced
  alias ReactorSideEffectsSubjectOrderRecorded

  @impl true
  def handle(%ReactorSideEffectsSubjectOrderPlaced{user_id: user_id}, context) do
    {:ok,
     %EventForEventSourceId{
       event_source_id: context.event_source_id,
       subject: user_id,
       event: %ReactorSideEffectsSubjectOrderRecorded{}
     }}
  end
end
```
