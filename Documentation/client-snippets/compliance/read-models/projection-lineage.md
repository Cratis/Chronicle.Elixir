```elixir
defmodule MyApp.Compliance.ReadModels.PersonName do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

defmodule MyApp.Compliance.ReadModels.EmployeeRegistered do
  use Cratis.Chronicle.Events.EventType, id: "compliance-read-models-employee-registered"

  schema do
    field :name, MyApp.Compliance.ReadModels.PersonName,
      default: %MyApp.Compliance.ReadModels.PersonName{}

    field :department, :string
  end
end

defmodule MyApp.Compliance.ReadModels.Employee do
  use Cratis.Chronicle.ReadModels.ReadModel

  # name reuses the same concept as the source event, so it is stored
  # encrypted at rest without repeating the pii declaration here.
  schema do
    field :id, :string

    field :name, MyApp.Compliance.ReadModels.PersonName,
      default: %MyApp.Compliance.ReadModels.PersonName{}

    field :department, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Compliance.ReadModels.EmployeeRegistered,
      set: [id: :event_source_id, name: :name, department: :department]
    )
  end
end
```
