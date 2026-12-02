```elixir
defmodule MyApp.Events.DecIndexUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "dec-index-user-registered"

  schema do
    field :name, :string
    field :email, :string
    field :registered_at, :string
  end
end

defmodule MyApp.ReadModels.DecIndexUserProfile do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
    field :registered_at, :string
  end
end

defmodule MyApp.Projections.DecIndexUserProfileProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecIndexUserProfile

  alias MyApp.Events.DecIndexUserRegistered

  @impl true
  def define(projection) do
    projection
    |> from(DecIndexUserRegistered)
  end
end
```
