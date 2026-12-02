```elixir
defmodule MyApp.DecFromEventSequenceEventSequences do
  def order_management, do: "order-management"
end

defmodule MyApp.Projections.DecFromEventSequenceOrderProjectionWithConstant do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecFromEventSequenceOrder,
    event_sequence: MyApp.DecFromEventSequenceEventSequences.order_management()

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.DecFromEventSequenceOrderCreated)
  end
end
```
