```elixir
defmodule MyApp.Events.TrialGrantedWithEnd do
  use Cratis.Chronicle.Events.EventType, id: "trial-granted-with-end"

  schema do
    field :days, :integer
    field :ends_at, :string
  end
end

defmodule MyApp.Events.TrialExpiredWithEnd do
  use Cratis.Chronicle.Events.EventType, id: "trial-expired-with-end"

  schema do
    field :ends_at, :string
  end
end

defmodule MyApp.TrialGrantService do
  alias Cratis.Chronicle.EventSequences.{EventForEventSourceId, EventLog, ScheduledEvent}
  alias MyApp.Events.{TrialExpiredWithEnd, TrialGrantedWithEnd}

  def grant_trial_with_end(vessel_id, days) do
    ends_at = DateTime.add(DateTime.utc_now(), days * 86_400, :second)
    iso = DateTime.to_iso8601(ends_at)

    # Nothing is appended or scheduled unless this returns {:ok, _}.
    EventLog.append_many_with_schedules(
      [
        %EventForEventSourceId{
          event_source_id: vessel_id,
          event: %TrialGrantedWithEnd{days: days, ends_at: iso}
        }
      ],
      [
        # The key comes from the business meaning. Granting again replaces the pending end.
        ScheduledEvent.new("trial:#{vessel_id}", ends_at, vessel_id, %TrialExpiredWithEnd{ends_at: iso})
      ]
    )
  end
end
```
