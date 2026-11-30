```elixir
defmodule EventProcessingAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-account-opened"

  schema do
    field :account_id, :string
  end
end

defmodule EventProcessingDepositMade do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-deposit-made"

  schema do
    field :amount, :string
  end
end

defmodule EventProcessingAccountClosed do
  use Cratis.Chronicle.Events.EventType, id: "event-processing-account-closed"

  schema do
  end
end

defmodule EventProcessingAccount do
  defstruct [:account_id, :balance, :is_active]
end

defmodule EventProcessingAccountReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: EventProcessingAccount

  alias EventProcessingAccountOpened
  alias EventProcessingDepositMade
  alias EventProcessingAccountClosed

  @impl true
  def reduce(%EventProcessingAccountOpened{} = event, _current, _context) do
    %EventProcessingAccount{account_id: event.account_id, balance: 0, is_active: true}
  end

  # Skip if the account doesn't exist or is no longer active
  def reduce(%EventProcessingDepositMade{}, nil, _context), do: nil
  def reduce(%EventProcessingDepositMade{}, %{is_active: false} = current, _context), do: current

  def reduce(%EventProcessingDepositMade{} = event, current, _context) do
    %{current | balance: current.balance + event.amount}
  end

  def reduce(%EventProcessingAccountClosed{}, nil, _context), do: nil
  def reduce(%EventProcessingAccountClosed{}, current, _context), do: %{current | is_active: false}
end
```
