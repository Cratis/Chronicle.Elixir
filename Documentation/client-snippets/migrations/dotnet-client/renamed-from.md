```elixir
defmodule MyApp.Events.MigrationsDotnetClientRenamedFromCustomerRegisteredV1 do
  use Cratis.Chronicle.Events.EventType, id: "dotnet-client-customer-registered", generation: 1

  schema do
    field :email_address, :string
  end
end

defmodule MyApp.Events.MigrationsDotnetClientRenamedFromCustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "dotnet-client-customer-registered", generation: 2

  schema do
    field :email, :string
  end
end

defmodule MyApp.Migrations.MigrationsDotnetClientRenamedFromCustomerRegisteredMigration do
  use Cratis.Chronicle.Events.Migration,
    from: {MyApp.Events.MigrationsDotnetClientRenamedFromCustomerRegisteredV1, generation: 1},
    to: {MyApp.Events.MigrationsDotnetClientRenamedFromCustomerRegistered, generation: 2}

  alias Cratis.Chronicle.Events.MigrationBuilder

  @impl true
  def upcast(builder), do: MigrationBuilder.renamed_from(builder, :email, :email_address)

  @impl true
  def downcast(builder), do: MigrationBuilder.renamed_from(builder, :email_address, :email)
end
```
