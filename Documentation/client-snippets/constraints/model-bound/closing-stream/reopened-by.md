```elixir
defmodule MyApp.Events.ConstraintsModelBoundClosingMonthReopened do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-closing-month-reopened"

  schema do
    field :month, :string
  end
end

defmodule MyApp.Events.ConstraintsModelBoundClosingMonthClosed do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-closing-month-closed"

  schema do
    field :month, :string
  end

  closes_stream event_stream_id_from: :month,
                reopened_by: [MyApp.Events.ConstraintsModelBoundClosingMonthReopened]
end
```
