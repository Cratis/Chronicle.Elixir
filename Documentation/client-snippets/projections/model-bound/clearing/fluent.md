```elixir
defmodule MyApp.Events.MbClearingFluentNoted do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-fluent-noted"

  schema do
    field :note, :string
  end
end

defmodule MyApp.Events.MbClearingFluentCleared do
  use Cratis.Chronicle.Events.EventType, id: "mb-clearing-fluent-cleared"

  schema do
  end
end

defmodule MyApp.ReadModels.MbClearingFluentProject do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :project_id, :string
    field :note, :string
  end
end

defmodule MyApp.Projections.MbClearingFluentProjectProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.MbClearingFluentProject

  # Elixir has one projection language, not a separate attribute vs. fluent-builder split —
  # `clear_with/2` is available on a model-bound read model and on a declarative projection alike.
  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MbClearingFluentNoted, set: [note: :note])
    |> clear_with(MyApp.Events.MbClearingFluentCleared, [:note])
  end
end
```
