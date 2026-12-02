```elixir
defmodule MyApp.Events.DecSimpleUserCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-simple-user-created"

  schema do
    field :name, :string
    field :email, :string
    field :created_at, :string
  end
end
```
