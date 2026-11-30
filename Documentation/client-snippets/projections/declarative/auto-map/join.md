```elixir title="AutoMap with a join"
defmodule MyApp.Events.AutoMapEmployeeHired do
  use Cratis.Chronicle.Events.EventType, id: "auto-map-employee-hired"

  schema do
    field :employee_name, :string
    field :department_id, :string
  end
end

defmodule MyApp.Events.AutoMapDepartmentRenamed do
  use Cratis.Chronicle.Events.EventType, id: "auto-map-department-renamed"

  schema do
    field :department_name, :string
  end
end

defmodule MyApp.ReadModels.AutoMapEmployee do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :employee_name, :string
    field :department_id, :string
    field :department_name, :string
  end
end

defmodule MyApp.Projections.AutoMapEmployeeProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.AutoMapEmployee

  alias MyApp.Events.{AutoMapEmployeeHired, AutoMapDepartmentRenamed}

  @impl true
  def define(projection) do
    projection
    |> from(AutoMapEmployeeHired)
    |> join(AutoMapDepartmentRenamed, on: :department_id)
  end
end
```
