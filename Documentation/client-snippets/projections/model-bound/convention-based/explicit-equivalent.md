```elixir title="Equivalent explicit mappings"
defmodule MyApp.Events.ExplicitConventionUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "explicit-convention-user-registered-v1"

  schema do
    field :name, :string
    field :email, :string
    field :registered_at, :string
  end
end

defmodule MyApp.ReadModels.ExplicitConventionUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ExplicitConventionUserRegistered

  schema do
    field :name, :string
    field :email, :string
    field :registered_at, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ExplicitConventionUserRegistered,
      set: [name: :name, email: :email, registered_at: :registered_at]
    )
  end
end
```
