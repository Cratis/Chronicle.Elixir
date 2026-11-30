```elixir title="Multiple convention events"
defmodule MyApp.Events.ConventionUserProfileCreated do
  use Cratis.Chronicle.Events.EventType, id: "convention-user-profile-created-v1"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Events.ConventionUserProfileUpdated do
  use Cratis.Chronicle.Events.EventType, id: "convention-user-profile-updated-v1"

  schema do
    field :name, :string
    field :email, :string
    field :phone, :string
  end
end

defmodule MyApp.ReadModels.ConventionUserProfile do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{ConventionUserProfileCreated, ConventionUserProfileUpdated}

  schema do
    field :name, :string
    field :email, :string
    field :phone, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ConventionUserProfileCreated)
    |> from(ConventionUserProfileUpdated)
  end
end
```
