```elixir
defmodule MyApp.Events.DecNotRewindableUserAction do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-user-action"

  schema do
    field :user_id, :string
    field :action_type, :string
    field :details, :string
  end
end

defmodule MyApp.Events.DecNotRewindableSystemEvent do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-system-event"

  schema do
    field :component_name, :string
    field :event_type, :string
    field :data, :string
  end
end
```
