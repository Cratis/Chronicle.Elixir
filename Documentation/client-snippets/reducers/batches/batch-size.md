```elixir
defmodule MyApp.Events.BatchStockReceived do
  use Cratis.Chronicle.Events.EventType, id: "batch-stock-received"

  schema do
    field :quantity, :integer
  end
end

defmodule MyApp.Events.BatchStockShipped do
  use Cratis.Chronicle.Events.EventType, id: "batch-stock-shipped"

  schema do
    field :quantity, :integer
  end
end

defmodule MyApp.ReadModels.BatchStockLevel do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :quantity, :integer
  end
end

defmodule MyApp.Reducers.BatchStockLevelReducer do
  use Cratis.Chronicle.Reducers.Reducer,
    model: MyApp.ReadModels.BatchStockLevel,
    batch_size: [max_events: 50, max_concurrency: 2]

  alias MyApp.Events.{BatchStockReceived, BatchStockShipped}
  alias MyApp.ReadModels.BatchStockLevel

  @observes BatchStockReceived
  @observes BatchStockShipped
  def fold(events, current, _context) do
    Enum.reduce(events, current || %BatchStockLevel{quantity: 0}, fn
      {%BatchStockReceived{quantity: quantity}, _context}, stock ->
        %{stock | quantity: stock.quantity + quantity}

      {%BatchStockShipped{quantity: quantity}, _context}, stock ->
        %{stock | quantity: stock.quantity - quantity}
    end)
  end
end
```
