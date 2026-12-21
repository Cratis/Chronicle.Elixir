```elixir
# Declare each personal field on the Elixir value object's schema.
defmodule MyApp.Compliance.Pii.Diagnosis do
  use Cratis.Chronicle.Schema

  schema do
    field :condition, :string, pii: true
    field :diagnosed_by, :string, pii: true
  end
end

defmodule MyApp.Events.DiagnosisRecorded do
  use Cratis.Chronicle.Events.EventType, id: "pii-diagnosis-recorded"

  schema do
    field :diagnosis, MyApp.Compliance.Pii.Diagnosis
  end
end
```
