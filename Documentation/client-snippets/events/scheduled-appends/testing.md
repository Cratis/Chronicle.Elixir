```elixir
defmodule MyApp.Events.TrialEndedInSpec do
  use Cratis.Chronicle.Events.EventType, id: "scheduled-appends-trial-ended-in-spec"

  schema do
    field :ends_at, :datetime
  end
end

defmodule MyApp.ScheduledAppendsTrialTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.Testing
  alias MyApp.Events.TrialEndedInSpec

  test "the scheduled event is appended when the clock reaches its due time" do
    {:ok, client} = Testing.start_supervised_client(event_types: [TrialEndedInSpec])
    on_exit(fn -> Testing.stop_supervised_client(client) end)

    start = ~U[2026-12-01 10:00:00Z]
    delay = 14 * 86_400
    due = DateTime.add(start, delay, :second)
    event = %TrialEndedInSpec{ends_at: due}
    :ok = Testing.set_time(client, start)

    {:ok, _} = EventLog.schedule_append("trial:vessel-1", due, "vessel-1", event, client: client)
    :ok = Testing.advance_time(client, delay - 1)
    assert Testing.appended_events(client, "vessel-1") == []

    :ok = Testing.advance_time(client, 1)
    assert [%{event: ^event}] = Testing.appended_events(client, "vessel-1")
  end
end
```
