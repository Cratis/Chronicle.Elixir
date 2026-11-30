```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueProjectCreated do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-project-created"

  schema do
    field :name, :string
    field :description, :string
  end

  unique(:name)
end
```
