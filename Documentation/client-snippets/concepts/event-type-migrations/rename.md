```elixir
defmodule MyApp.Events.MigrationsRenamePaymentProcessedV1 do
  use Cratis.Chronicle.Events.EventType, id: "payment-processed", generation: 1

  schema do
    field :old_amount, :string
  end
end

defmodule MyApp.Events.MigrationsRenamePaymentProcessed do
  use Cratis.Chronicle.Events.EventType, id: "payment-processed", generation: 2

  schema do
    field :amount, :string
  end
end

defmodule MyApp.Migrations.MigrationsRenamePaymentProcessedMigration do
  use Cratis.Chronicle.Events.Migration,
    from: {MyApp.Events.MigrationsRenamePaymentProcessedV1, generation: 1},
    to: {MyApp.Events.MigrationsRenamePaymentProcessed, generation: 2}

  alias Cratis.Chronicle.Events.MigrationBuilder

  @impl true
  def upcast(builder) do
    builder
    |> MigrationBuilder.rename_property(:old_amount, :amount)
  end

  @impl true
  def downcast(builder) do
    builder
    |> MigrationBuilder.rename_property(:amount, :old_amount)
  end
end
```
