```elixir
defmodule MyApp.Events.MigrationsDotnetClientDefaultValueTaskCreatedV1 do
  use Cratis.Chronicle.Events.EventType, id: "dotnet-client-task-created", generation: 1

  schema do
    field :title, :string
  end
end

defmodule MyApp.Events.MigrationsDotnetClientDefaultValueTaskCreated do
  use Cratis.Chronicle.Events.EventType, id: "dotnet-client-task-created", generation: 2

  schema do
    field :title, :string
    field :status, :string
    field :retry_count, :string
    field :enabled, :string
  end
end

defmodule MyApp.Migrations.MigrationsDotnetClientDefaultValueTaskCreatedMigration do
  use Cratis.Chronicle.Events.Migration,
    from: {MyApp.Events.MigrationsDotnetClientDefaultValueTaskCreatedV1, generation: 1},
    to: {MyApp.Events.MigrationsDotnetClientDefaultValueTaskCreated, generation: 2}

  alias Cratis.Chronicle.Events.MigrationBuilder

  @impl true
  def upcast(builder) do
    builder
    |> MigrationBuilder.default_value(:status, "active")
    |> MigrationBuilder.default_value(:retry_count, 0)
    |> MigrationBuilder.default_value(:enabled, true)
  end

  @impl true
  def downcast(builder) do
    # status, retry_count, and enabled did not exist in generation 1 — nothing to map back
    builder
  end
end
```
