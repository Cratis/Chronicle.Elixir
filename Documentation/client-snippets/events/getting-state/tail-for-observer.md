```elixir
defmodule MyApp.Events.GettingStateObserverProgressSomethingHappened do
  use Cratis.Chronicle.Events.EventType, id: "getting-state-observer-progress-something-happened"

  schema do
  end
end

defmodule MyApp.Reactors.GettingStateObserverProgressReactor do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.GettingStateObserverProgressSomethingHappened

  @impl true
  def handle(%GettingStateObserverProgressSomethingHappened{}, _context), do: :ok
end

defmodule MyApp.GettingStateObserverProgress do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Reactors.GettingStateObserverProgressReactor

  def get_relevant_tail do
    # Uses the event types the reactor's handle/2 clauses match to compute the relevant tail.
    EventLog.get_tail_sequence_number_for_observer(GettingStateObserverProgressReactor)
  end
end
```
