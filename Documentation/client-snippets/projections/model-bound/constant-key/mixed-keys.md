```elixir
defmodule MyApp.Events.ConstantKeyUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-user-registered-v1"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.ConstantKeyOrderPlacedGlobal do
  use Cratis.Chronicle.Events.EventType, id: "constant-key-order-placed-global-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.UserDashboard do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{ConstantKeyUserRegistered, ConstantKeyOrderPlacedGlobal}

  schema do
    field :user_id, :string
    field :name, :string
    field :platform_total_orders, :integer
  end

  # Regular, per-instance key — one document per user.
  @impl true
  def define(projection) do
    projection
    |> from(ConstantKeyUserRegistered, set: [user_id: :event_source_id, name: :name])
    |> from(ConstantKeyOrderPlacedGlobal,
      key: "$value(global-stats)",
      count: :platform_total_orders
    )
  end

  # A literal key routes this counter to a single shared document instead —
  # "global-stats", not the per-user instance above.
end
```
