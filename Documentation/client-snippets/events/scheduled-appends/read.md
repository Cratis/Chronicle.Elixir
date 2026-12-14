```elixir
defmodule MyApp.TrialReport do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.EventSequences.ScheduledAppend

  def report(vessel_id) do
    {:ok, one} = EventLog.get_scheduled_append("trial:#{vessel_id}")

    with %ScheduledAppend{state: :failed} <- one do
      IO.puts("#{one.key} failed after #{one.attempts} attempts: #{one.last_error}")
    end

    {:ok, pending} = EventLog.get_scheduled_appends(event_source_id: vessel_id, state: :pending)
    Enum.each(pending, &IO.puts("#{&1.key} is due #{DateTime.to_iso8601(&1.due)}"))
  end
end
```
