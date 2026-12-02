```elixir title="Events"
defmodule MyApp.Events.DecRwjUserAddedToGroup do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-user-added-to-group"

  schema do
    field :group_id, :string
  end
end

defmodule MyApp.Events.DecRwjGroupDeleted do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-group-deleted"

  schema do
  end
end

defmodule MyApp.Events.DecRwjGroupDeletedWithKey do
  use Cratis.Chronicle.Events.EventType, id: "dec-rwj-group-deleted-with-key"

  schema do
    field :deleted_group_id, :string
  end
end
```
