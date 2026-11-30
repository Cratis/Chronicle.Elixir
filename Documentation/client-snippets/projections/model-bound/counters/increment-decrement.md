```elixir
defmodule MyApp.Events.CountersUserConnected do
  use Cratis.Chronicle.Events.EventType, id: "counters-user-connected-v1"

  schema do
  end
end

defmodule MyApp.Events.CountersUserDisconnected do
  use Cratis.Chronicle.Events.EventType, id: "counters-user-disconnected-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.CountersServerStatistics do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{CountersUserConnected, CountersUserDisconnected}

  schema do
    field :server_id, :string
    field :active_connections, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(CountersUserConnected,
      set: [server_id: :event_source_id],
      add: [active_connections: 1]
    )
    |> from(CountersUserDisconnected, subtract: [active_connections: 1])
  end
end
```
