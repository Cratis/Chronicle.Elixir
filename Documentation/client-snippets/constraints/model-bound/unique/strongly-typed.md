```elixir
defmodule MyApp.Concepts.ConstraintsModelBoundUniqueEmailAddress do
  use Cratis.Chronicle.Concept, type: :string
end

defmodule MyApp.Events.ConstraintsModelBoundUniqueAuthorRegistered do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-author-registered"

  unique :email, name: "UniqueAuthorEmail"

  schema do
    field :email, MyApp.Concepts.ConstraintsModelBoundUniqueEmailAddress, default: %MyApp.Concepts.ConstraintsModelBoundUniqueEmailAddress{}
  end
end
```
