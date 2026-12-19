```elixir
defmodule MyApp.Seeders.EvtSeedingCorrection do
  use Cratis.Chronicle.Seeding.Seeder

  alias Cratis.Chronicle.Seeding
  alias MyApp.Events.EvtSeedingUserRegistered

  @impl true
  def seed(builder) do
    Seeding.for(builder, EvtSeedingUserRegistered, "user-123", [
      struct!(EvtSeedingUserRegistered, email: "john@example.com", display_name: "John Doe")
    ])
  end

  def register(client, event_store) do
    # Use a fresh buffer rather than retrying the original entries.
    %Seeding{client: client, event_store: event_store}
    |> seed()
    |> Seeding.register()
  end
end
```
