```elixir title="Multiple joins"
defmodule MyApp.Events.DecJoinsMultipleEmployeeAssigned do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-multiple-employee-assigned"

  schema do
    field :group_id, :string
    field :department_id, :string
    field :location_id, :string
  end
end

defmodule MyApp.Events.DecJoinsMultipleGroupCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-multiple-group-created"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.DecJoinsMultipleDepartmentCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-multiple-department-created"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.DecJoinsMultipleLocationUpdated do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-multiple-location-updated"

  schema do
    field :address, :string
  end
end

defmodule MyApp.ReadModels.DecJoinsMultipleEmployeeSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :group_id, :string
    field :group_name, :string
    field :department_id, :string
    field :department_name, :string
    field :location_id, :string
    field :location_address, :string
  end
end

defmodule MyApp.Projections.DecJoinsMultipleEmployeeSummaryProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecJoinsMultipleEmployeeSummary

  alias MyApp.Events.{
    DecJoinsMultipleEmployeeAssigned,
    DecJoinsMultipleGroupCreated,
    DecJoinsMultipleDepartmentCreated,
    DecJoinsMultipleLocationUpdated
  }

  @impl true
  def define(projection) do
    projection
    |> from(DecJoinsMultipleEmployeeAssigned)
    |> join(DecJoinsMultipleGroupCreated, on: :group_id)
    |> join(DecJoinsMultipleDepartmentCreated, on: :department_id)
    |> join(DecJoinsMultipleLocationUpdated, on: :location_id)
  end
end
```
