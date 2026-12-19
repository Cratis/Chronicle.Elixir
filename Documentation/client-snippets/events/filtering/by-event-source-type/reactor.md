```elixir
defmodule MyApp.Events.FilterBySourceTypeCustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "filter-by-source-type-customer-registered"

  schema do
    field :email_address, :string, pii: true
  end
end

defmodule MyApp.FilterBySourceTypeCustomerRegistration do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.FilterBySourceTypeCustomerRegistered

  def register(customer_id, email_address) do
    EventLog.append(customer_id, %FilterBySourceTypeCustomerRegistered{email_address: email_address},
      event_source_type: "customer"
    )
  end
end

defmodule MyApp.Reactors.FilterBySourceTypeCustomerWelcome do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.FilterBySourceTypeCustomerRegistered

  # Filter inside the handler; the kernel still delivers other source types.
  @impl true
  def handle(%FilterBySourceTypeCustomerRegistered{}, %{event_source_type: "customer"}),
    do: IO.puts("Customer welcome requested.")

  def handle(%FilterBySourceTypeCustomerRegistered{}, _context), do: :ok
end
```
