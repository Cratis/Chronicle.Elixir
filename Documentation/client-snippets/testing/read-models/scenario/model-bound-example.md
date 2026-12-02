```elixir
defmodule MyApp.Events.TestingReadModelScenarioModelBoundShipmentDispatched do
  use Cratis.Chronicle.Events.EventType,
    id: "testing-read-model-scenario-model-bound-shipment-dispatched"

  schema do
    field :carrier, :string
  end
end

defmodule MyApp.Events.TestingReadModelScenarioModelBoundShipmentDelivered do
  use Cratis.Chronicle.Events.EventType,
    id: "testing-read-model-scenario-model-bound-shipment-delivered"

  schema do
    field :delivered_at, :string
  end
end

defmodule MyApp.ReadModels.TestingReadModelScenarioModelBoundDeliveryStatus do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.{
    TestingReadModelScenarioModelBoundShipmentDelivered,
    TestingReadModelScenarioModelBoundShipmentDispatched
  }

  schema do
    field :shipment_id, :string
    field :carrier, :string
    field :delivered_at, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(TestingReadModelScenarioModelBoundShipmentDispatched,
      set: [shipment_id: :event_source_id, carrier: :carrier]
    )
    |> from(TestingReadModelScenarioModelBoundShipmentDelivered,
      set: [delivered_at: :delivered_at]
    )
  end
end

defmodule MyApp.TestingReadModelScenarioModelBoundExampleTest do
  use ExUnit.Case, async: true

  alias MyApp.Events.{
    TestingReadModelScenarioModelBoundShipmentDelivered,
    TestingReadModelScenarioModelBoundShipmentDispatched
  }

  alias MyApp.ReadModels.TestingReadModelScenarioModelBoundDeliveryStatus

  test "a delivered shipment keeps its carrier and gets a delivery time" do
    shipment_id = "shipment-1"

    {:ok, status} =
      Cratis.Chronicle.Testing.Projections.apply_event(
        TestingReadModelScenarioModelBoundDeliveryStatus,
        nil,
        %TestingReadModelScenarioModelBoundShipmentDispatched{carrier: "FedEx"},
        shipment_id
      )

    {:ok, status} =
      Cratis.Chronicle.Testing.Projections.apply_event(
        TestingReadModelScenarioModelBoundDeliveryStatus,
        status,
        %TestingReadModelScenarioModelBoundShipmentDelivered{delivered_at: DateTime.utc_now()},
        shipment_id
      )

    assert status.carrier == "FedEx"
    assert %DateTime{} = status.delivered_at
  end
end
```
