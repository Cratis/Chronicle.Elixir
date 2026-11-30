```elixir title="Convention-based mapping"
defmodule MyApp.Events.ConventionUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "convention-user-registered-v1"

  schema do
    field :name, :string
    field :email, :string
    field :registered_at, :string
  end
end

defmodule MyApp.ReadModels.ConventionUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ConventionUserRegistered

  schema do
    field :name, :string
    field :email, :string
    field :registered_at, :string
  end

  # No `set:` list — matching field names are mapped automatically.
  @impl true
  def define(projection) do
    projection
    |> from(ConventionUserRegistered)
  end
end
```
