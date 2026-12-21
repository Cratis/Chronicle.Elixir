```elixir
defmodule PassiveReducersAnalysisOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "passive-reducers-analysis-order-placed"

  schema do
    field :customer_key, :string
    field :order_value_cents, :integer
  end
end

defmodule PassiveReducersCustomerBehaviorAnalysis do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :unique_customers, :integer
    field :average_order_value_cents, :float
    field :orders_by_hour, {:map, :integer}
    field :customers_seen, {:map, :boolean}
    field :order_count, :integer
    field :total_order_value_cents, :integer
  end
end

defmodule PassiveReducersCustomerBehaviorAnalysisReducer do
  use Cratis.Chronicle.Reducers.Reducer,
    model: PassiveReducersCustomerBehaviorAnalysis,
    active: false

  alias PassiveReducersAnalysisOrderPlaced
  alias PassiveReducersCustomerBehaviorAnalysis

  @impl true
  def reduce(%PassiveReducersAnalysisOrderPlaced{} = event, current, context) do
    analysis = current || %PassiveReducersCustomerBehaviorAnalysis{}
    {:ok, occurred, _offset} = DateTime.from_iso8601(context.occurred)
    hour = Integer.to_string(occurred.hour)
    customers_seen = Map.put(analysis.customers_seen, event.customer_key, true)
    order_count = analysis.order_count + 1
    total_cents = analysis.total_order_value_cents + event.order_value_cents

    %{
      analysis
      | unique_customers: map_size(customers_seen),
        average_order_value_cents: total_cents / order_count,
        orders_by_hour: Map.update(analysis.orders_by_hour, hour, 1, &(&1 + 1)),
        customers_seen: customers_seen,
        order_count: order_count,
        total_order_value_cents: total_cents
    }
  end
end

defmodule PassiveReducersAnalysis do
  alias Cratis.Chronicle.{Client, ReadModels}

  # Register only this analysis on a dedicated client with no materialized sink.
  def client_child(connection_string, event_store) do
    {Client,
     name: __MODULE__,
     connection_string: connection_string,
     event_store: event_store,
     default_sink_type_id: :none,
     discover: false,
     event_types: [PassiveReducersAnalysisOrderPlaced],
     reducers: [PassiveReducersCustomerBehaviorAnalysisReducer]}
  end

  # ReadModels.get/3 would return the stored (empty) instance of a passive reducer;
  # DecisionReads folds the analysis from the event source's events.
  def analyze(event_source_id) do
    with {:ok, read} <-
           ReadModels.DecisionReads.get_detached(PassiveReducersCustomerBehaviorAnalysis, event_source_id,
             client: __MODULE__
           ) do
      {:ok, read.instance}
    end
  end
end
```
