```elixir
defmodule MyApp.Events.FilterByTagCustomerRegistered do
  use Cratis.Chronicle.Events.EventType,
    id: "filter-by-tag-customer-registered", tags: ["customer-lifecycle"]

  schema do
    field :email_address, :string, pii: true
  end
end

defmodule MyApp.FilterByTagCustomerRegistration do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.FilterByTagCustomerRegistered

  def register(customer_id, email_address) do
    EventLog.append(customer_id, %FilterByTagCustomerRegistered{email_address: email_address},
      tags: ["vip", "onboarding"]
    )
  end
end

defmodule MyApp.Reactors.FilterByTagVipWelcome do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.FilterByTagCustomerRegistered

  # Check the plain tag inside the handler; delivery is not filtered at the kernel.
  @impl true
  def handle(%FilterByTagCustomerRegistered{}, %{tags: tags}) do
    if "vip" in tags, do: IO.puts("VIP welcome requested."), else: :ok
  end
end
```
