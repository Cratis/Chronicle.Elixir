```elixir
defmodule MyApp.Events.TrialEnded do
  use Cratis.Chronicle.Events.EventType, id: "trial-ended"

  schema do
    field :ends_at, :string
  end
end

defmodule MyApp.TrialService do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.EventSequences.ScheduledAppends.ScheduleResult

  def grant_trial(vessel_id, days) do
    ends_at = DateTime.add(DateTime.utc_now(), days * 86_400, :second)

    # The key comes from the business meaning. Granting again replaces the pending schedule.
    case EventLog.schedule_append(
           "trial:#{vessel_id}",
           ends_at,
           vessel_id,
           %MyApp.Events.TrialEnded{ends_at: DateTime.to_iso8601(ends_at)}
         ) do
      {:ok, %ScheduleResult{status: :rejected, errors: errors}} -> {:error, errors}
      {:ok, %ScheduleResult{} = result} -> {:ok, result.revision}
      # The connected kernel is too old; nothing was sent.
      {:error, :scheduled_appends_not_supported} = error -> error
      {:error, _reason} = error -> error
    end
  end
end
```
