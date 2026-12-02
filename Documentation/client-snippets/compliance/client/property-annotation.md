```elixir
defmodule MyApp.Events.ComplianceClientEmployeeRegistered do
  use Cratis.Chronicle.Events.EventType, id: "compliance-client-employee-registered"

  schema do
    field :first_name, :string, pii: true
    field :last_name, :string, pii: true
    field :department, :string
    field :start_date, :string
  end

end
```
