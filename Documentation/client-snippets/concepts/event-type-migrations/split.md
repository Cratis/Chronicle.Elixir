```elixir
defmodule MyApp.Events.MigrationsSplitPersonRegisteredV1 do
  use Cratis.Chronicle.Events.EventType, id: "person-registered", generation: 1

  schema do
    field :full_name, :string
  end
end

defmodule MyApp.Events.MigrationsSplitPersonRegistered do
  use Cratis.Chronicle.Events.EventType, id: "person-registered", generation: 2

  schema do
    field :first_name, :string
    field :last_name, :string
  end
end

defmodule MyApp.Migrations.MigrationsSplitPersonRegisteredMigration do
  use Cratis.Chronicle.Events.Migration,
    from: {MyApp.Events.MigrationsSplitPersonRegisteredV1, generation: 1},
    to: {MyApp.Events.MigrationsSplitPersonRegistered, generation: 2}

  alias Cratis.Chronicle.Events.MigrationBuilder

  @impl true
  def upcast(builder) do
    builder
    # Gets first part
    |> MigrationBuilder.split_property(:full_name, :first_name, " ", 0)
    # Gets second part
    |> MigrationBuilder.split_property(:full_name, :last_name, " ", 1)
  end

  @impl true
  def downcast(builder) do
    builder
    |> MigrationBuilder.combine_properties([:first_name, :last_name], :full_name, " ")
  end
end
```
