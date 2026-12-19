```elixir
defmodule MyApp.ReadModels.SelfReplayBalance do
  use Cratis.Chronicle.ReadModels.ReadModel
  use Cratis.Chronicle.Reducers.Reducer, model: __MODULE__

  require Logger

  schema do
    field :balance, :integer
  end

  @impl true
  def reduce(%SelfBalanceAdded{amount: amount}, current, _context) do
    balance = if current, do: current.balance, else: 0
    %__MODULE__{balance: balance + amount}
  end

  # Elixir invokes optional callbacks directly, without a service scope.
  @impl true
  def on_replay_begin, do: Logger.info("Balance replay began")

  @impl true
  def on_replay_end, do: Logger.info("Balance replay ended")

  @impl true
  def on_partition_replay_begin(_partition), do: Logger.info("Balance partition replay began")

  @impl true
  def on_partition_replay_end(_partition), do: Logger.info("Balance partition replay ended")
end
```
