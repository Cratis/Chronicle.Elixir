```elixir
defmodule IdempotentPaymentDue do
  use Cratis.Chronicle.Events.EventType, id: "idempotent-payment-due"

  schema do
    field :order_id, :string
    field :amount, :string
  end
end

defmodule IdempotentPaymentGateway do
  def charge(_order_id, _amount), do: :ok
end

# Your storage, not Chronicle's. One row per completed delivery, keyed by its identity.
defmodule IdempotentDeliveryReceipts do
  def completed?(_delivery_id), do: false
  def complete(_delivery_id), do: :ok
end

defmodule IdempotentBilling do
  use Cratis.Chronicle.Reactors.Reactor

  @impl true
  def handle(%IdempotentPaymentDue{} = event, %{delivery_id: delivery_id}) do
    if IdempotentDeliveryReceipts.completed?(delivery_id) do
      :ok
    else
      with :ok <- IdempotentPaymentGateway.charge(event.order_id, event.amount) do
        IdempotentDeliveryReceipts.complete(delivery_id)
      end
    end
  end
end
```
