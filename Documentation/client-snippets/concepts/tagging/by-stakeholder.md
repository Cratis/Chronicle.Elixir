```elixir
defmodule MyApp.Events.TaggingByStakeholderExample do
  use Cratis.Chronicle.Events.EventType,
    id: "tagging-by-stakeholder-example",
    tags: ["Customer", "Operations", "Finance", "Support", "Executive"]

  schema do
    field :data, :string
  end
end
```
