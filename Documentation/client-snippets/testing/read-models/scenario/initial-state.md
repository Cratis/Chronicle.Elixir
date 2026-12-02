```elixir
defmodule MyApp.Events.TestingReadModelScenarioItemAdded do
  use Cratis.Chronicle.Events.EventType, id: "testing-read-model-scenario-item-added"

  schema do
  end
end

defmodule MyApp.ReadModels.TestingReadModelScenarioCountingReadModel do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.TestingReadModelScenarioItemAdded

  schema do
    field :count, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(TestingReadModelScenarioItemAdded, count: :count)
  end
end

defmodule MyApp.TestingReadModelScenarioInitialStateTest do
  use ExUnit.Case, async: true

  alias MyApp.Events.TestingReadModelScenarioItemAdded
  alias MyApp.ReadModels.TestingReadModelScenarioCountingReadModel

  test "events are applied on top of an initial state" do
    initial = %TestingReadModelScenarioCountingReadModel{count: 10}

    {:ok, counting} =
      Cratis.Chronicle.Testing.Projections.apply_event(
        TestingReadModelScenarioCountingReadModel,
        initial,
        %TestingReadModelScenarioItemAdded{},
        "counter-#{System.unique_integer([:positive])}"
      )

    assert counting.count == 11
  end
end
```
