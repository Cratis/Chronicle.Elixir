```elixir
defmodule MyApp.Events.TestingReadModelScenarioSomeEvent do
  use Cratis.Chronicle.Events.EventType, id: "testing-read-model-scenario-some-event"

  schema do
    field :value, :string
  end
end

defmodule MyApp.Events.TestingReadModelScenarioSomeOtherEvent do
  use Cratis.Chronicle.Events.EventType, id: "testing-read-model-scenario-some-other-event"

  schema do
    field :value, :string
  end
end

defmodule MyApp.ReadModels.TestingReadModelScenarioMyReadModel do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.TestingReadModelScenarioSomeEvent

  schema do
    field :id, :string
    field :value, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(TestingReadModelScenarioSomeEvent, set: [id: :event_source_id, value: :value])
  end
end

defmodule MyApp.TestingReadModelScenarioBasicTest do
  use ExUnit.Case, async: true

  alias MyApp.Events.{
    TestingReadModelScenarioSomeEvent,
    TestingReadModelScenarioSomeOtherEvent
  }

  alias MyApp.ReadModels.TestingReadModelScenarioMyReadModel

  test "only the matching event projects a value" do
    event_source_id = "item-#{System.unique_integer([:positive])}"

    {:ok, instance} =
      Cratis.Chronicle.Testing.Projections.apply_event(
        TestingReadModelScenarioMyReadModel,
        nil,
        %TestingReadModelScenarioSomeEvent{value: "expected value"},
        event_source_id
      )

    # An event with no matching `from/2` declaration leaves the instance unchanged.
    {:ok, ^instance} =
      Cratis.Chronicle.Testing.Projections.apply_event(
        TestingReadModelScenarioMyReadModel,
        instance,
        %TestingReadModelScenarioSomeOtherEvent{value: 42},
        event_source_id
      )

    assert instance.value == "expected value"
  end
end
```
