```elixir
defmodule MyApp.Events.TaggingByPurposeExample do
  use Cratis.Chronicle.Events.EventType,
    id: "tagging-by-purpose-example",
    tags: ["Analytics", "Reporting", "Integration", "Alerting", "Monitoring", "Automation"]

  schema do
    field :data, :string
  end
end
```
