```elixir
defmodule MyApp.Events.PiiAttrEmployeeRegistered do
  use Cratis.Chronicle.Events.EventType, id: "pii-attr-employee-registered"

  schema do
    field :first_name, :string, pii: true
    field :last_name, :string, pii: true
    field :department, :string
  end

end
```
