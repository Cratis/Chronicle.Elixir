```elixir
# Surrogate key as event source identifier — no pii declared.
defmodule MyApp.Compliance.PiiWithConcepts.SurrogateEmployeeId do
  use Cratis.Chronicle.Concept, type: :uuid, event_source_id: true
end

defmodule MyApp.Compliance.PiiWithConcepts.SurrogateNationalId do
  use Cratis.Chronicle.Concept, type: :string
  pii("National ID number — sensitive personal identifier")
end

defmodule MyApp.Compliance.PiiWithConcepts.SurrogatePersonName do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

# Sensitive values stored in PII-marked concept fields instead.
defmodule MyApp.Compliance.PiiWithConcepts.SurrogateEmployeeRegistered do
  use Cratis.Chronicle.Events.EventType, id: "pii-with-concepts-surrogate-employee-registered"

  schema do
    field :national_id, MyApp.Compliance.PiiWithConcepts.SurrogateNationalId, default: %MyApp.Compliance.PiiWithConcepts.SurrogateNationalId{}
    field :name, MyApp.Compliance.PiiWithConcepts.SurrogatePersonName, default: %MyApp.Compliance.PiiWithConcepts.SurrogatePersonName{}
  end
end
```
