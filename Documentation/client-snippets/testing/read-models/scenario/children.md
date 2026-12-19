```elixir
defmodule MyApp.Events.TestingReadModelScenarioChildrenTimesheetStarted do
  use Cratis.Chronicle.Events.EventType, id: "testing-read-model-scenario-children-timesheet-started"

  schema do
    field :year, :integer
  end
end

defmodule MyApp.Events.TestingReadModelScenarioChildrenDayRecorded do
  use Cratis.Chronicle.Events.EventType, id: "testing-read-model-scenario-children-day-recorded"

  schema do
    field :day, :date
    field :hours, :float
  end
end

defmodule MyApp.ReadModels.TestingReadModelScenarioChildrenTimesheetDay do
  use Cratis.Chronicle.Schema

  schema do
    field :day, :date
    field :hours, :float
  end
end

defmodule MyApp.ReadModels.TestingReadModelScenarioChildrenTimesheet do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    TestingReadModelScenarioChildrenDayRecorded,
    TestingReadModelScenarioChildrenTimesheetStarted
  }

  alias MyApp.ReadModels.TestingReadModelScenarioChildrenTimesheetDay

  from_event TestingReadModelScenarioChildrenTimesheetStarted

  schema do
    field :id, :string, set_from_event_source_id: TestingReadModelScenarioChildrenTimesheetStarted
    field :year, :integer

    field :days, {:list, TestingReadModelScenarioChildrenTimesheetDay},
      children_from: {TestingReadModelScenarioChildrenDayRecorded, key: :day, identified_by: :day}
  end
end

defmodule MyApp.TestingReadModelScenarioChildrenTest do
  alias MyApp.Events.{
    TestingReadModelScenarioChildrenDayRecorded,
    TestingReadModelScenarioChildrenTimesheetStarted
  }

  alias MyApp.ReadModels.TestingReadModelScenarioChildrenTimesheet

  use Cratis.Chronicle.Testing.ReadModelScenario,
    event_types: [
      TestingReadModelScenarioChildrenTimesheetStarted,
      TestingReadModelScenarioChildrenDayRecorded
    ]

  test "recorded days appear on the timesheet", %{scenario: scenario} do
    timesheet_id = "timesheet-1"

    given_events(scenario, timesheet_id, [
      %TestingReadModelScenarioChildrenTimesheetStarted{year: 2026},
      %TestingReadModelScenarioChildrenDayRecorded{day: ~D[2026-06-01], hours: 7.5},
      %TestingReadModelScenarioChildrenDayRecorded{day: ~D[2026-06-02], hours: 8.0}
    ])

    assert %{days: [%{day: ~D[2026-06-01], hours: 7.5}, %{day: ~D[2026-06-02], hours: 8.0}]} =
             read_model(scenario, TestingReadModelScenarioChildrenTimesheet, timesheet_id)
  end
end
```
