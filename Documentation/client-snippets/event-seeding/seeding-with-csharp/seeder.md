```elixir
defmodule MyApp.Events.EvtSeedingSeederUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "evt-seeding-seeder-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end
end

defmodule MyApp.Events.EvtSeedingSeederEmailVerified do
  use Cratis.Chronicle.Events.EventType, id: "evt-seeding-seeder-email-verified"

  schema do
    field :email, :string
  end
end

defmodule MyApp.Seeders.EvtSeedingUserSeeding do
  use Cratis.Chronicle.Seeding.Seeder

  alias MyApp.Events.{EvtSeedingSeederEmailVerified, EvtSeedingSeederUserRegistered}

  @impl true
  def seed(builder) do
    builder
    |> Cratis.Chronicle.Seeding.for(EvtSeedingSeederUserRegistered, "user-123", [
      %EvtSeedingSeederUserRegistered{email: "john@example.com", display_name: "John"}
    ])
    |> Cratis.Chronicle.Seeding.for_event_source("user-456", [
      %EvtSeedingSeederUserRegistered{email: "jane@example.com", display_name: "Jane"},
      %EvtSeedingSeederEmailVerified{email: "jane@example.com"}
    ])
  end
end
```
