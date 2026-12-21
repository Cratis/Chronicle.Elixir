```elixir
defmodule ReactorSideEffectsStreamIdOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-stream-id-order-placed"

  schema do
    field :tenant_id, :string
  end
end

defmodule ReactorSideEffectsStreamIdOrderRecorded do
  use Cratis.Chronicle.Events.EventType, id: "reactor-side-effects-stream-id-order-recorded"

  schema do
  end
end

defmodule ReactorSideEffectsStreamIdTenantReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias ReactorSideEffectsStreamIdOrderPlaced
  alias ReactorSideEffectsStreamIdOrderRecorded

  @impl true
  def handle(%ReactorSideEffectsStreamIdOrderPlaced{tenant_id: tenant_id}, context) do
    {:ok,
     %EventForEventSourceId{
       event_source_id: context.event_source_id,
       event_stream_id: tenant_id,
       event: %ReactorSideEffectsStreamIdOrderRecorded{}
     }}
  end
end
```
