```elixir
defmodule MyApp.Events.CreateOnceAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "create-once-account-opened"

  schema do
    field :owner, :string
  end

  # At most one AccountOpened is ever appended for the same event source.
  unique_event_type()
end
```
