```elixir
defmodule MyApp.Events.CountersUserLoggedIn do
  use Cratis.Chronicle.Events.EventType, id: "counters-user-logged-in-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.CountersUserStatistics do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.CountersUserLoggedIn

  schema do
    field :user_id, :string
    field :login_count, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(CountersUserLoggedIn,
      set: [user_id: :event_source_id],
      add: [login_count: 1]
    )
  end
end
```
