```elixir
defmodule MyApp.Events.UcUserRegisteredOnce do
  use Cratis.Chronicle.Events.EventType, id: "uc-user-registered-once"

  schema do
    field :email, :string
    field :display_name, :string
  end

  unique_event_type()
end
```
