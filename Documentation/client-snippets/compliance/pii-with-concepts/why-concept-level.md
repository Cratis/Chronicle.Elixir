```elixir
# Property-level: requires repeating pii/1,2 on every event.
defmodule MyApp.Compliance.PiiWithConcepts.EmployeeRegisteredComparison do
  use Cratis.Chronicle.Events.EventType, id: "pii-with-concepts-employee-registered-comparison"
  schema do
    field :name, :string, pii: true
    field :department, :string
  end

end

defmodule MyApp.Compliance.PiiWithConcepts.EmployeeNameChangedComparison do
  use Cratis.Chronicle.Events.EventType, id: "pii-with-concepts-employee-name-changed-comparison"
  schema do
    field :new_name, :string, pii: true
  end

  # Easy to forget — a plaintext value would be written with no warning.
end

# Concept-level: declare once, apply everywhere automatically.
defmodule MyApp.Compliance.PiiWithConcepts.PersonNameComparison do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

defmodule MyApp.Compliance.PiiWithConcepts.EmployeeRegisteredComparisonGood do
  use Cratis.Chronicle.Events.EventType, id: "pii-with-concepts-employee-registered-comparison-good"

  schema do
    field :name, MyApp.Compliance.PiiWithConcepts.PersonNameComparison, default: %MyApp.Compliance.PiiWithConcepts.PersonNameComparison{}
    field :department, :string
  end
end

defmodule MyApp.Compliance.PiiWithConcepts.EmployeeNameChangedComparisonGood do
  use Cratis.Chronicle.Events.EventType, id: "pii-with-concepts-employee-name-changed-comparison-good"

  # Also encrypted — no extra annotation needed.
  schema do
    field :new_name, MyApp.Compliance.PiiWithConcepts.PersonNameComparison, default: %MyApp.Compliance.PiiWithConcepts.PersonNameComparison{}
  end
end
```
