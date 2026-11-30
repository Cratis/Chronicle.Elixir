```elixir title="Combine specific mappings with every-event metadata"
defmodule MyApp.Events.UserRegisteredForEvery do
  use Cratis.Chronicle.Events.EventType, id: "user-registered-for-every-v1"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.UserNameChangedForEvery do
  use Cratis.Chronicle.Events.EventType, id: "user-name-changed-for-every-v1"

  schema do
    field :new_name, :string
  end
end

defmodule MyApp.Events.UserEmailChangedForEvery do
  use Cratis.Chronicle.Events.EventType, id: "user-email-changed-for-every-v1"

  schema do
    field :new_email, :string
  end
end

defmodule MyApp.ReadModels.UserProfileFromEvery do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{UserEmailChangedForEvery, UserNameChangedForEvery, UserRegisteredForEvery}

  schema do
    field :id, :string
    field :name, :string
    field :email, :string
    field :last_updated, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(UserRegisteredForEvery,
      set: [
        id: :event_source_id,
        name: :name,
        email: :email
      ]
    )
    |> from(UserNameChangedForEvery, set: [name: :new_name])
    |> from(UserEmailChangedForEvery, set: [email: :new_email])
    |> from_every(set: [last_updated: :occurred])
  end
end
```
