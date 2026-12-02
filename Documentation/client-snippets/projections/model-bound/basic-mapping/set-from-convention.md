```elixir title="Convention-based set mapping"
defmodule MyApp.Events.UserRegisteredForProfile do
  use Cratis.Chronicle.Events.EventType, id: "user-registered-for-profile"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.ReadModels.UserProfile do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.UserRegisteredForProfile

  schema do
    field :id, :string
    field :name, :string
    field :email, :string
  end

  # `name` and `email` are mapped automatically from the matching event
  # fields by convention — only the key/id needs to be told where to come
  # from.
  @impl true
  def define(projection) do
    projection
    |> from(UserRegisteredForProfile, set: [id: :event_source_id])
  end
end
```
