```elixir
defmodule MyApp.Events.UcUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "uc-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end

  unique(:email, name: "UniqueEmail")
end
```
