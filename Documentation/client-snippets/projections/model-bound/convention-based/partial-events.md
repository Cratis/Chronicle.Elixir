```elixir title="Partial event shapes"
defmodule MyApp.Events.ConventionPartialUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "convention-partial-user-registered-v1"

  schema do
    field :email, :string
  end
end

defmodule MyApp.Events.ConventionPartialUserCompleted do
  use Cratis.Chronicle.Events.EventType, id: "convention-partial-user-completed-v1"

  schema do
    field :first_name, :string
    field :last_name, :string
    field :phone, :string
  end
end

defmodule MyApp.ReadModels.ConventionPartialUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{ConventionPartialUserRegistered, ConventionPartialUserCompleted}

  schema do
    field :email, :string
    field :first_name, :string
    field :last_name, :string
    field :phone, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ConventionPartialUserRegistered)
    |> from(ConventionPartialUserCompleted)
  end
end
```
