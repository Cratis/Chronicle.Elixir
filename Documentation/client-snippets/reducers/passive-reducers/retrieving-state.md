```elixir
defmodule PassiveReducersReportingService do
  # Cratis.Chronicle.read_model/2 returns the stored instance, which a passive
  # reducer never fills. Fold the current state from the events instead.
  def generate_report(report_id) do
    with {:ok, read} <-
           Cratis.Chronicle.ReadModels.DecisionReads.get_detached(PassiveReducersMonthlyRevenueReport, report_id) do
      {:ok, read.instance}
    end
  end
end
```
