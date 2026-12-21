```elixir
defmodule MyApp.Events.FilterByTagMultiCustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "filter-by-tag-multi-customer-registered"

  schema do
    field :email_address, :string, pii: true
  end
end

defmodule MyApp.Reactors.FilterByTagMultiPriorityNotifications do
  use Cratis.Chronicle.Reactors.Reactor

  alias MyApp.Events.FilterByTagMultiCustomerRegistered

  # Check for either plain tag after delivery, not in the kernel's subscription.
  @impl true
  def handle(%FilterByTagMultiCustomerRegistered{}, %{tags: tags}) do
    if "vip" in tags or "priority" in tags do
      IO.puts("Priority welcome requested.")
    else
      :ok
    end
  end
end
```
