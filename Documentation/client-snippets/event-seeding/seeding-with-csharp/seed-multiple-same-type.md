```elixir
defmodule MyApp.Events.EvtSeedingMultiSameTypeUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "evt-seeding-multi-same-type-user-registered"

  schema do
    field :email, :string
    field :display_name, :string
  end
end

defmodule MyApp.Seeders.EvtSeedingMultipleSameTypeSeeding do
  use Cratis.Chronicle.Seeding.Seeder

  alias MyApp.Events.EvtSeedingMultiSameTypeUserRegistered

  @impl true
  def seed(builder) do
    Cratis.Chronicle.Seeding.for(builder, EvtSeedingMultiSameTypeUserRegistered, "user-123", [
      %EvtSeedingMultiSameTypeUserRegistered{email: "john@example.com", display_name: "John"},
      %EvtSeedingMultiSameTypeUserRegistered{email: "jane@example.com", display_name: "Jane"}
    ])
  end
end
```
