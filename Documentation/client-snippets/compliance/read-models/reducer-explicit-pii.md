```elixir
defmodule MyApp.Compliance.ReadModels.ReducerPersonName do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

defmodule MyApp.Compliance.ReadModels.PatientAdmitted do
  use Cratis.Chronicle.Events.EventType, id: "compliance-read-models-patient-admitted"

  schema do
    field :name, MyApp.Compliance.ReadModels.ReducerPersonName, default: %MyApp.Compliance.ReadModels.ReducerPersonName{}
    field :admitted_at, :string
  end
end

defmodule MyApp.Compliance.ReadModels.PatientSummary do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :patient_id, :string
    field :name, :string, pii: true
    field :last_admitted_at, :string
  end

  # A reducer assigns name as a plain string, so it needs its own explicit
  # pii/1,2 declaration — it is not itself a Cratis.Chronicle.Concept field here.
end

defmodule MyApp.Compliance.ReadModels.PatientSummaryReducer do
  use Cratis.Chronicle.Reducers.Reducer, model: MyApp.Compliance.ReadModels.PatientSummary

  @impl true
  def reduce(%MyApp.Compliance.ReadModels.PatientAdmitted{} = event, _model, context) do
    %MyApp.Compliance.ReadModels.PatientSummary{
      patient_id: context.event_source_id,
      name: event.name,
      last_admitted_at: context.occurred
    }
  end
end
```
