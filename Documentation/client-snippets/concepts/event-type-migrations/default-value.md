```elixir
defmodule MyApp.Events.MigrationsDefaultValueOrderShippedV1 do
  use Cratis.Chronicle.Events.EventType, id: "order-shipped", generation: 1

  schema do
    field :tracking_number, :string
  end
end

defmodule MyApp.Events.MigrationsDefaultValueOrderShipped do
  use Cratis.Chronicle.Events.EventType, id: "order-shipped", generation: 2

  schema do
    field :tracking_number, :string
    field :retry_count, :string
    field :description, :string
  end
end

defmodule MyApp.Migrations.MigrationsDefaultValueOrderShippedMigration do
  use Cratis.Chronicle.Events.Migration,
    from: {MyApp.Events.MigrationsDefaultValueOrderShippedV1, generation: 1},
    to: {MyApp.Events.MigrationsDefaultValueOrderShipped, generation: 2}

  alias Cratis.Chronicle.Events.MigrationBuilder

  @impl true
  def upcast(builder) do
    builder
    |> MigrationBuilder.default_value(:retry_count, 42)
    |> MigrationBuilder.default_value(:description, "default string")
  end

  @impl true
  def downcast(builder) do
    # retry_count and description did not exist in generation 1 — nothing to map back
    builder
  end
end
```
