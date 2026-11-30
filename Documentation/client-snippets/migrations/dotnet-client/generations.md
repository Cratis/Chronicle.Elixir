```elixir
defmodule MyApp.Events.MigrationsDotnetClientAuthorRegistered do
  use Cratis.Chronicle.Events.EventType, id: "dotnet-client-author-registered", generation: 2

  schema do
    field :first_name, :string
    field :last_name, :string
  end
end

defmodule MyApp.Events.MigrationsDotnetClientAuthorRegisteredV1 do
  use Cratis.Chronicle.Events.EventType,
    generation_for: MyApp.Events.MigrationsDotnetClientAuthorRegistered,
    generation: 1

  schema do
    field :name, :string
  end
end
```
