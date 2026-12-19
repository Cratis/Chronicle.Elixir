```elixir
defmodule MyApp.DeliveryArtifacts do
  alias Cratis.Chronicle.Client
  alias Cratis.Chronicle.Discovery.Report
  alias MyApp.Events.TestingReadModelScenarioModelBoundShipmentDispatched
  alias MyApp.ReadModels.TestingReadModelScenarioModelBoundDeliveryStatus

  def has_delivery_artifacts?(client) do
    # Inspect the running client's startup report rather than a scenario artifact provider.
    report = Client.discovery_report(client)

    has_module?(report, :read_model, TestingReadModelScenarioModelBoundDeliveryStatus) and
      has_module?(report, :event_type, TestingReadModelScenarioModelBoundShipmentDispatched)
  end

  defp has_module?(report, kind, module) do
    Enum.any?(Report.of_kind(report, kind), &(&1.module == module))
  end
end
```
