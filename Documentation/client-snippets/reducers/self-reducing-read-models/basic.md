```elixir
defmodule SelfBalanceAdded do
  use Cratis.Chronicle.Events.EventType, id: "self-balance-added"

  schema do
    field :amount, :integer
  end
end

defmodule SelfBalanceCleared do
  use Cratis.Chronicle.Events.EventType, id: "self-balance-cleared"

  schema do
  end
end

defmodule SelfAccountBalance do
  use Cratis.Chronicle.ReadModels.ReadModel
  use Cratis.Chronicle.Reducers.Reducer, model: __MODULE__

  schema do
    field :balance, :integer
  end

  @impl true
  def reduce(%SelfBalanceAdded{amount: amount}, current, _context) do
    balance = if current, do: current.balance, else: 0
    %__MODULE__{balance: balance + amount}
  end

  def reduce(%SelfBalanceCleared{}, _current, _context), do: nil
end
```
