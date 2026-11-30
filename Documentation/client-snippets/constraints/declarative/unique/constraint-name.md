```elixir
defmodule MyApp.Events.ConstraintsUniqueNamedUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-named-user-registered"

  unique :email, name: "UniqueEmail"

  schema do
    field :email, :string
  end
end
```
