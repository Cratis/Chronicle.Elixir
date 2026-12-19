```elixir
defmodule MyApp.InboxEvents do
  alias Cratis.Chronicle.EventSequences.EventLog

  def for_event_source(source_event_store, event_source_id) do
    # Elixir accepts the per-source inbox sequence as a string.
    EventLog.get_for_event_source(event_source_id,
      event_sequence_id: "inbox-#{source_event_store}",
      decode: true
    )
  end
end
```
