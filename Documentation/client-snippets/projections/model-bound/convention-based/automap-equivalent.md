```elixir title="Model-bound and declarative AutoMap"
defmodule MyApp.Events.ConventionEquivalentUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "convention-equivalent-user-registered-v1"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.ReadModels.ConventionEquivalentUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.Projections.ConventionEquivalentProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.ConventionEquivalentUser

  alias MyApp.Events.ConventionEquivalentUserRegistered

  # No `set:` list — matching field names are mapped automatically, the same
  # way the model-bound `from` declaration on the read model itself would.
  @impl true
  def define(projection) do
    projection
    |> from(ConventionEquivalentUserRegistered)
  end
end
```
