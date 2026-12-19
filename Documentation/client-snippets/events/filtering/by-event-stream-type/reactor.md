```elixir
defmodule MyApp.Events.FilterByStreamTypePaymentCaptured do
  use Cratis.Chronicle.Events.EventType, id: "filter-by-stream-type-payment-captured"

  schema do
    field :amount_cents, :integer
  end
end

defmodule MyApp.FilterByStreamTypePayments do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.FilterByStreamTypePaymentCaptured

  def capture(payment_id, amount_cents) do
    EventLog.append(payment_id, %FilterByStreamTypePaymentCaptured{amount_cents: amount_cents},
      event_stream_type: "payments"
    )
  end
end

defmodule MyApp.Reactors.FilterByStreamTypePaymentNotifications do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.FilterByStreamTypePaymentCaptured

  # Filter inside the handler; the kernel still delivers other stream types.
  @impl true
  def handle(%FilterByStreamTypePaymentCaptured{}, %{event_stream_type: "payments"}),
    do: IO.puts("Payment notification requested.")

  def handle(%FilterByStreamTypePaymentCaptured{}, _context), do: :ok
end
```
