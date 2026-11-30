```elixir title="Count function"
defmodule MyApp.Events.DecFunctionsUserLoggedIn do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-user-logged-in"

  schema do
    field :username, :string
  end
end

defmodule MyApp.Events.DecFunctionsUserPerformedAction do
  use Cratis.Chronicle.Events.EventType, id: "dec-functions-user-performed-action"

  schema do
    field :username, :string
    field :action_type, :string
  end
end

defmodule MyApp.ReadModels.DecFunctionsUserActivity do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :username, :string
    field :login_count, :integer
    field :action_count, :integer
  end
end

defmodule MyApp.Projections.DecFunctionsUserActivityProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecFunctionsUserActivity

  alias MyApp.Events.{DecFunctionsUserLoggedIn, DecFunctionsUserPerformedAction}

  @impl true
  def define(projection) do
    projection
    |> from(DecFunctionsUserLoggedIn, count: :login_count)
    |> from(DecFunctionsUserPerformedAction, count: :action_count)
  end
end
```
