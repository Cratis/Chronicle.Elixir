```elixir
defmodule MyApp.ExternalServicesRegisterGrpc do
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder

  def register_customers_grpc(token) do
    Cratis.Chronicle.ExternalServices.register("CustomersGrpc", fn builder ->
      builder
      |> DefinitionBuilder.grpc("https://customers.example.com")
      |> DefinitionBuilder.with_bearer_token(token)
      |> DefinitionBuilder.allow_writes()
      |> DefinitionBuilder.grpc_upsert("Put", "customers.Customers/Put", "id", :idempotent, "customer")
      |> DefinitionBuilder.grpc_remove("Delete", "customers.Customers/Delete", "id", :idempotent)
      |> DefinitionBuilder.grpc_read("Get", "customers.Customers/Get", "id")
    end)
  end
end
```
