```elixir
defmodule MyApp.Events.TaggingByDomainExample do
  use Cratis.Chronicle.Events.EventType,
    id: "tagging-by-domain-example",
    tags: ["Sales", "Inventory", "Customer", "Shipping"]

  schema do
    field :data, :string
  end
end
```
