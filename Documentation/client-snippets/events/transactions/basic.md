```elixir
defmodule MyApp.Events.TransactionalOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "TransactionalOrderPlaced"

  schema do
    field :order_id, :string
    field :total_amount, :string
  end
end

defmodule MyApp.Events.TransactionalInventoryReserved do
  use Cratis.Chronicle.Events.EventType, id: "TransactionalInventoryReserved"

  schema do
    field :sku, :string
    field :quantity, :string
  end
end

defmodule MyApp.TransactionalOrderWorkflow do
  alias Cratis.Chronicle.Transactions.UnitOfWork
  alias MyApp.Events.{TransactionalInventoryReserved, TransactionalOrderPlaced}

  def commit_order do
    unit_of_work = UnitOfWork.begin()

    try do
      :ok =
        Cratis.Chronicle.append("order-123", %TransactionalOrderPlaced{
          order_id: "order-123",
          total_amount: 99.95
        })

      :ok =
        Cratis.Chronicle.append("inventory-widget", %TransactionalInventoryReserved{
          sku: "widget",
          quantity: 1
        })

      :ok = UnitOfWork.commit(unit_of_work)
    rescue
      exception ->
        UnitOfWork.rollback(unit_of_work)
        reraise exception, __STACKTRACE__
    end
  end
end
```
