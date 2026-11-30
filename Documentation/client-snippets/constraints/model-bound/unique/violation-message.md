```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueMessageProjectCreated do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-message-project-created"

  schema do
    field :name, :string
    field :description, :string
  end

  unique(:name, message: "A project with this name already exists.")
end
```
