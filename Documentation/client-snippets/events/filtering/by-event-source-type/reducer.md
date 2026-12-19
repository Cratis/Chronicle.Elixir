```elixir
defmodule MyApp.Events.FilterBySourceTypeInvoiceIssued do
  use Cratis.Chronicle.Events.EventType, id: "filter-by-source-type-invoice-issued"

  schema do
    field :amount_cents, :integer
  end
end

defmodule MyApp.ReadModels.FilterBySourceTypeCustomerInvoiceTotal do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :amount_cents, :integer
  end
end

defmodule MyApp.Reducers.FilterBySourceTypeCustomerInvoiceTotal do
  use Cratis.Chronicle.Reducers.Reducer,
    model: MyApp.ReadModels.FilterBySourceTypeCustomerInvoiceTotal

  alias MyApp.Events.FilterBySourceTypeInvoiceIssued
  alias MyApp.ReadModels.FilterBySourceTypeCustomerInvoiceTotal

  # Filter inside the reducer; the kernel still delivers other source types.
  @impl true
  def reduce(%FilterBySourceTypeInvoiceIssued{amount_cents: amount}, current, %{
        event_source_type: "customer"
      }) do
    total = current || %FilterBySourceTypeCustomerInvoiceTotal{}
    %{total | amount_cents: total.amount_cents + amount}
  end

  def reduce(%FilterBySourceTypeInvoiceIssued{}, current, _context), do: current
end

defmodule MyApp.FilterBySourceTypeInvoicing do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.FilterBySourceTypeInvoiceIssued

  def issue_customer_invoice(customer_id, amount_cents) do
    EventLog.append(customer_id, %FilterBySourceTypeInvoiceIssued{amount_cents: amount_cents},
      event_source_type: "customer"
    )
  end
end
```
