```elixir
defmodule MyApp.Compliance.Client.ConceptUsagePersonName do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

defmodule MyApp.Compliance.Client.EmployeeRegisteredWithConcept do
  use Cratis.Chronicle.Events.EventType, id: "compliance-client-employee-registered-with-concept"

  schema do
    field :name, MyApp.Compliance.Client.ConceptUsagePersonName, default: %MyApp.Compliance.Client.ConceptUsagePersonName{}
    field :department, :string
  end
end

defmodule MyApp.Compliance.Client.EmployeeNameChanged do
  use Cratis.Chronicle.Events.EventType, id: "compliance-client-employee-name-changed"

  # Also encrypted — reuses the same concept.
  schema do
    field :new_name, MyApp.Compliance.Client.ConceptUsagePersonName, default: %MyApp.Compliance.Client.ConceptUsagePersonName{}
  end
end
```
