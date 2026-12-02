```elixir title="AutoMap by convention"
defmodule MyApp.Events.AutoMapUserCreated do
  use Cratis.Chronicle.Events.EventType, id: "auto-map-user-created"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.AutoMapUserRenamed do
  use Cratis.Chronicle.Events.EventType, id: "auto-map-user-renamed"

  schema do
    field :name, :string
  end
end

defmodule MyApp.ReadModels.AutoMapUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Projections.AutoMapUserProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.AutoMapUser

  alias MyApp.Events.{AutoMapUserCreated, AutoMapUserRenamed}

  @impl true
  def define(projection) do
    projection
    |> from(AutoMapUserCreated)
    |> from(AutoMapUserRenamed)
  end
end
```
