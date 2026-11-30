```elixir title="Events"
defmodule MyApp.Events.DecJoinsUserCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-user-created"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.DecJoinsUserAssignedToGroup do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-user-assigned-to-group"

  schema do
    field :user_id, :string
    field :group_id, :string
  end
end

defmodule MyApp.Events.DecJoinsGroupCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-group-created"

  schema do
    field :name, :string
    field :description, :string
  end
end

defmodule MyApp.Events.DecJoinsGroupRenamed do
  use Cratis.Chronicle.Events.EventType, id: "dec-joins-group-renamed"

  schema do
    field :new_name, :string
  end
end
```
