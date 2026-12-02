```elixir
defmodule MyApp.Events.UcDedicatedUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "uc-dedicated-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end

  unique(:email,
    name: "UcDedicatedUniqueEmail",
    ignore_casing: true,
    message: "That email address is already in use."
  )
end

defmodule MyApp.Events.UcDedicatedUserEmailChanged do
  use Cratis.Chronicle.Events.EventType, id: "uc-dedicated-user-email-changed"

  schema do
    field :new_email, :string
  end

  unique(:new_email,
    name: "UcDedicatedUniqueEmail",
    ignore_casing: true,
    message: "That email address is already in use."
  )
end

defmodule MyApp.Events.UcDedicatedUserRemoved do
  use Cratis.Chronicle.Events.EventType, id: "uc-dedicated-user-removed"

  schema do
  end

  remove_constraint("UcDedicatedUniqueEmail")
end
```
