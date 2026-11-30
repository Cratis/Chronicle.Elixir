```elixir
defmodule MyApp.Events.DecNotRewindablePaymentProcessed do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-payment-processed"

  schema do
    field :payment_id, :string
    field :amount, :float
  end
end

defmodule MyApp.ReadModels.DecNotRewindableLedgerEntry do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :recorded_at, :string
    field :transaction_type, :string
  end
end

defmodule MyApp.Projections.DecNotRewindableTransactionLedgerProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecNotRewindableLedgerEntry,
    not_rewindable: true

  @impl true
  def define(projection) do
    projection
    |> from_every(set: [recorded_at: :occurred])
    |> from(MyApp.Events.DecNotRewindablePaymentProcessed,
      set: [transaction_type: "$value(PAYMENT)"]
    )
  end
end
```
