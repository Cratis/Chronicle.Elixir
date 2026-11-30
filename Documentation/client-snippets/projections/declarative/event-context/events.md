```elixir title="Events"
defmodule MyApp.Events.DecEventContextUserLoggedIn do
  use Cratis.Chronicle.Events.EventType, id: "dec-event-context-user-logged-in"

  schema do
    field :username, :string
  end
end

defmodule MyApp.Events.DecEventContextUserPerformedAction do
  use Cratis.Chronicle.Events.EventType, id: "dec-event-context-user-performed-action"

  schema do
    field :user_id, :string
    field :action_type, :string
  end
end
```
