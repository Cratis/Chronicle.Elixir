```elixir
defmodule MyApp.Events.DetachedOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "decision-reads-detached-order-placed"

  schema do
  end
end

defmodule MyApp.ReadModels.DetachedOrderEligibility do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
  end

  @impl true
  def define(projection) do
    from(projection, MyApp.Events.DetachedOrderPlaced, set: [id: :event_source_id])
  end
end

defmodule MyApp.PlaceOrderFromDetachedRead do
  alias Cratis.Chronicle
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.ReadModels.{DecisionConflict, DecisionReads}
  alias Cratis.Chronicle.Transactions.UnitOfWork
  alias MyApp.Events.DetachedOrderPlaced
  alias MyApp.ReadModels.DetachedOrderEligibility

  def place(order_id) do
    with {:ok, %{instance: nil} = read} <-
           DecisionReads.get_detached(DetachedOrderEligibility, order_id) do
      # Enroll the detached read in the unit of work that commits the append.
      result =
        Chronicle.decide(fn unit_of_work ->
          :ok = UnitOfWork.add_decision_read(unit_of_work, read)
          EventLog.append(order_id, %DetachedOrderPlaced{})
        end)

      case result do
        {:ok, :ok} -> :placed
        {:error, %DecisionConflict{}} -> :conflict
        {:error, _reason} = error -> error
      end
    else
      {:ok, _read} -> :already_placed
      {:error, _reason} = error -> error
    end
  end
end
```
