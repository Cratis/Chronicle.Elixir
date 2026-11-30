```elixir title="Constant key"
defmodule MyApp.Events.DecConstantKeyOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "dec-constant-key-order-placed"

  schema do
    field :total, :string
  end
end

defmodule MyApp.ReadModels.DecConstantKeyGlobalCounter do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :total_orders, :integer
  end
end

defmodule MyApp.Projections.DecConstantKeyGlobalCounterProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecConstantKeyGlobalCounter

  alias MyApp.Events.DecConstantKeyOrderPlaced

  @impl true
  def define(projection) do
    projection
    |> from(DecConstantKeyOrderPlaced,
      key: "global",
      count: :total_orders
    )
  end
end
```
