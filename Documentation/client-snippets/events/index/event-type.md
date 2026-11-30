```elixir
defmodule MyApp.Events.EventsIndexTypeEmployeeRegistered do
  use Cratis.Chronicle.Events.EventType, id: "events-index-type-employee-registered"

  schema do
    field :first_name, :string
    field :last_name, :string
  end
end
```
