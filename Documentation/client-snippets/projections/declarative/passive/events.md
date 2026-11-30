```elixir title="Events"
defmodule MyApp.Events.DecPassiveUserCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-passive-user-created"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.DecPassiveUserUpdated do
  use Cratis.Chronicle.Events.EventType, id: "dec-passive-user-updated"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.DecPassiveUserLoggedIn do
  use Cratis.Chronicle.Events.EventType, id: "dec-passive-user-logged-in"

  schema do
    field :login_time, :string
  end
end
```
