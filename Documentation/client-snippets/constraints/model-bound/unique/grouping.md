```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end

  unique(:email, name: "UniqueEmail")
end

defmodule MyApp.Events.ConstraintsModelBoundUniqueUserEmailChanged do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-user-email-changed"

  schema do
    field :new_email, :string
  end

  unique(:new_email, name: "UniqueEmail")
end
```
