```elixir title="Declarative from_every"
defmodule MyApp.Events.UserCreatedDeclarativeEvery do
  use Cratis.Chronicle.Events.EventType, id: "user-created-declarative-every-v1"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.UserEmailChangedDeclarativeEvery do
  use Cratis.Chronicle.Events.EventType, id: "user-email-changed-declarative-every-v1"

  schema do
    field :email, :string
  end
end

defmodule MyApp.ReadModels.UserProfileDeclarativeEvery do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :last_updated, :string
  end
end

defmodule MyApp.Projections.UserProfileDeclarativeEveryProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.UserProfileDeclarativeEvery

  alias MyApp.Events.{UserCreatedDeclarativeEvery, UserEmailChangedDeclarativeEvery}

  @impl true
  def define(projection) do
    projection
    |> from(UserCreatedDeclarativeEvery,
      set: [
        name: :name,
        email: :email
      ]
    )
    |> from(UserEmailChangedDeclarativeEvery, set: [email: :email])
    |> from_every(set: [last_updated: :occurred])
  end
end
```
