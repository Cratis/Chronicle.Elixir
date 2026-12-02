```elixir
defmodule MyApp.Events.UcUserRemoved do
  use Cratis.Chronicle.Events.EventType, id: "uc-user-removed"

  schema do
    field :user_id, :string
  end

  remove_constraint("UniqueEmail")
end
```
