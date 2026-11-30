```elixir title="Model-bound set mapping"
defmodule MyApp.Events.UserRegisteredForContact do
  use Cratis.Chronicle.Events.EventType, id: "user-registered-for-contact-v1"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.ReadModels.UserContact do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.UserRegisteredForContact

  schema do
    field :id, :string
    field :name, :string
    field :email, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(UserRegisteredForContact,
      set: [
        id: :event_source_id,
        email: :email,
        name: :name
      ]
    )
  end
end
```
