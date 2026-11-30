```elixir
defmodule MyApp.Events.SetValueInvoiceIssued do
  use Cratis.Chronicle.Events.EventType, id: "set-value-invoice-issued-v1"

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Events.SetValueInvoicePaid do
  use Cratis.Chronicle.Events.EventType, id: "set-value-invoice-paid-v1"

  schema do
  end
end

defmodule MyApp.ReadModels.SetValueInvoice do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{SetValueInvoiceIssued, SetValueInvoicePaid}

  schema do
    field :id, :string
    field :amount, :integer
    field :status, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(SetValueInvoiceIssued,
      set: [id: :event_source_id, amount: :amount, status: "$value(issued)"]
    )
    |> from(SetValueInvoicePaid, set: [status: "$value(paid)"])
  end
end
```
