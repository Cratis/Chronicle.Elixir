```elixir
defmodule MyApp.Events.EvtSeedingUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "evt-seeding-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end
end

defmodule MyApp.Events.EvtSeedingEmailVerified do
  use Cratis.Chronicle.Events.EventType, id: "evt-seeding-email-verified"

  schema do
    field :email, :string
  end
end

defmodule MyApp.Events.EvtSeedingProfileUpdated do
  use Cratis.Chronicle.Events.EventType, id: "evt-seeding-profile-updated"

  schema do
    field :display_name, :string
  end
end

defmodule MyApp.Events.EvtSeedingOrderPlaced do
  use Cratis.Chronicle.Events.EventType, id: "evt-seeding-order-placed"

  schema do
    field :user_id, :string
    field :amount, :string
  end
end
```
