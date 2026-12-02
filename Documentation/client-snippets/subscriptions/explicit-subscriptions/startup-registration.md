```elixir
defmodule MyApp.Events.SubscriptionsStartupShipmentDispatched do
  use Cratis.Chronicle.Events.EventType, id: "subscriptions-startup-shipment-dispatched"

  schema do
    field :order_id, :string
  end
end

defmodule MyApp.Events.SubscriptionsStartupStockAdjusted do
  use Cratis.Chronicle.Events.EventType, id: "subscriptions-startup-stock-adjusted"

  schema do
    field :item_id, :string
    field :delta, :string
  end
end

defmodule MyApp.SubscriptionsStartupApplication do
  use Application

  alias Cratis.Chronicle.EventStoreSubscriptions.DefinitionBuilder
  alias MyApp.Events.{SubscriptionsStartupShipmentDispatched, SubscriptionsStartupStockAdjusted}

  @impl true
  def start(_type, _args) do
    children = [
      {Cratis.Chronicle.Client,
       connection_string: "chronicle://localhost:35000",
       event_store: "quickstart"}
    ]

    supervisor = Supervisor.start_link(children, strategy: :one_for_one)

    # Safe to call on every application startup — Chronicle treats a repeated
    # subscription id as idempotent and creates no duplicate.
    :ok =
      Cratis.Chronicle.subscribe_to_event_store(
        "orders-from-fulfillment",
        "fulfillment-service",
        fn builder ->
          DefinitionBuilder.with_event_type(builder, SubscriptionsStartupShipmentDispatched)
        end,
        []
      )

    :ok =
      Cratis.Chronicle.subscribe_to_event_store(
        "inventory-from-warehouse",
        "warehouse-service",
        fn builder ->
          DefinitionBuilder.with_event_type(builder, SubscriptionsStartupStockAdjusted)
        end,
        []
      )

    supervisor
  end
end
```
