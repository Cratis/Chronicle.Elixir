```elixir
defmodule MyApp.TrialCancellation do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.EventSequences.ScheduledAppends.CancelResult

  def cancel(vessel_id) do
    {:ok, result} = EventLog.cancel_scheduled_append("trial:#{vessel_id}")

    # Cancelled now or earlier: the event is guaranteed never to be appended by this schedule.
    # :delivered or :delivering: it is too late.
    CancelResult.cancelled?(result)
  end
end
```
