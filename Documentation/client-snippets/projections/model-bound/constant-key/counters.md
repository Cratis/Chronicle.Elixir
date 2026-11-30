```elixir
defmodule MyApp.Events.ConstantKeyOrderPlacedForMetrics do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-order-placed-for-metrics-v1"

  schema do
  end
end

defmodule MyApp.Events.ConstantKeyUserLoggedIn do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-user-logged-in-v1"

  schema do
  end
end

defmodule MyApp.Events.ConstantKeyUserLoggedOut do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-user-logged-out-v1"

  schema do
  end
end

defmodule MyApp.Events.ConstantKeyErrorOccurred do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-error-occurred-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.SystemMetrics do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    ConstantKeyOrderPlacedForMetrics,
    ConstantKeyUserLoggedIn,
    ConstantKeyUserLoggedOut,
    ConstantKeyErrorOccurred
  }

  schema do
    field :total_orders, :integer
    field :active_sessions, :integer
    field :total_errors, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(ConstantKeyOrderPlacedForMetrics,
      key: "$value(metrics)",
      count: :total_orders
    )
    |> from(ConstantKeyUserLoggedIn,
      key: "$value(metrics)",
      add: [active_sessions: 1]
    )
    |> from(ConstantKeyUserLoggedOut,
      key: "$value(metrics)",
      subtract: [active_sessions: 1]
    )
    |> from(ConstantKeyErrorOccurred,
      key: "$value(metrics)",
      count: :total_errors
    )
  end
end
```
