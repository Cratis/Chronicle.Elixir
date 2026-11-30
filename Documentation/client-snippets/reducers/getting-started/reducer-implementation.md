```elixir
defmodule MyApp.Events.ReducersGettingStartedOrderCreated do
  use Cratis.Chronicle.Events.EventType, id: "reducers-getting-started-order-created"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Events.ReducersGettingStartedItemAddedToOrder do
  use Cratis.Chronicle.Events.EventType, id: "reducers-getting-started-item-added-to-order"

  schema do
    field :price, :string
    field :quantity, :string
  end
end

defmodule MyApp.Events.ReducersGettingStartedItemRemovedFromOrder do
  use Cratis.Chronicle.Events.EventType, id: "reducers-getting-started-item-removed-from-order"

  schema do
    field :price, :string
    field :quantity, :string
  end
end

defmodule MyApp.Reducers.ReducersGettingStartedOrderSummaryReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.ReadModels.ReducersGettingStartedOrderSummary

  alias MyApp.Events.{
    ReducersGettingStartedItemAddedToOrder,
    ReducersGettingStartedItemRemovedFromOrder,
    ReducersGettingStartedOrderCreated
  }

  @impl true
  def reduce(%ReducersGettingStartedOrderCreated{} = event, _model, context) do
    %MyApp.ReadModels.ReducersGettingStartedOrderSummary{
      order_id: event.order_id,
      total_amount: 0,
      item_count: 0,
      last_updated: Map.get(context, :occurred)
    }
  end

  # Skip if order not created yet
  def reduce(%ReducersGettingStartedItemAddedToOrder{}, nil, _context), do: nil

  def reduce(%ReducersGettingStartedItemAddedToOrder{} = event, model, context) do
    %{
      model
      | total_amount: model.total_amount + event.price * event.quantity,
        item_count: model.item_count + event.quantity,
        last_updated: Map.get(context, :occurred)
    }
  end

  # Skip if order not created yet
  def reduce(%ReducersGettingStartedItemRemovedFromOrder{}, nil, _context), do: nil

  def reduce(%ReducersGettingStartedItemRemovedFromOrder{} = event, model, context) do
    %{
      model
      | total_amount: model.total_amount - event.price * event.quantity,
        item_count: model.item_count - event.quantity,
        last_updated: Map.get(context, :occurred)
    }
  end
end
```
