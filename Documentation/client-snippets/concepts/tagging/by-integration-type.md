```elixir
defmodule MyApp.Events.TaggingByIntegrationTypeExample do
  use Cratis.Chronicle.Events.EventType,
    id: "tagging-by-integration-type-example",
    tags: ["Notifications", "ExternalAPI", "MessageQueue", "FileSystem"]

  schema do
    field :data, :string
  end
end
```
