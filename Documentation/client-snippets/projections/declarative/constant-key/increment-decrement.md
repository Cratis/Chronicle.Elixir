```elixir title="Increment/decrement with a constant key"
defmodule MyApp.Events.DecConstantKeyUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-user-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.DecConstantKeyUserLoggedIn do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-user-logged-in"

  schema do
  end
end

defmodule MyApp.Events.DecConstantKeyUserLoggedOut do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-user-logged-out"

  schema do
  end
end

defmodule MyApp.ReadModels.DecConstantKeySiteStatistics do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :total_users, :integer
    field :active_sessions, :integer
  end
end

defmodule MyApp.Projections.DecConstantKeySiteStatisticsProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecConstantKeySiteStatistics

  alias MyApp.Events.{
    DecConstantKeyUserRegistered,
    DecConstantKeyUserLoggedIn,
    DecConstantKeyUserLoggedOut
  }

  @impl true
  def define(projection) do
    projection
    |> from(DecConstantKeyUserRegistered,
      key: "site",
      count: :total_users
    )
    |> from(DecConstantKeyUserLoggedIn,
      key: "site",
      add: [active_sessions: 1]
    )
    |> from(DecConstantKeyUserLoggedOut,
      key: "site",
      subtract: [active_sessions: 1]
    )
  end
end
```
