```elixir title="Declarative FromAll"
defmodule MyApp.Events.UserCreatedDeclarativeAll do
  use Cratis.Chronicle.Events.EventType, id: "user-created-declarative-all-v1"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.UserEmailChangedDeclarativeAll do
  use Cratis.Chronicle.Events.EventType, id: "user-email-changed-declarative-all-v1"

  schema do
    field :email, :string
  end
end

defmodule MyApp.ReadModels.UserProfileDeclarativeAll do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :last_updated, :string
  end
end

defmodule MyApp.Projections.UserProfileDeclarativeAllProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.UserProfileDeclarativeAll

  alias MyApp.Events.{UserCreatedDeclarativeAll, UserEmailChangedDeclarativeAll}

  @impl true
  def define(projection) do
    projection
    |> from(UserCreatedDeclarativeAll)
    |> from(UserEmailChangedDeclarativeAll)
    |> from_every(set: [last_updated: :occurred])
  end
end
```
