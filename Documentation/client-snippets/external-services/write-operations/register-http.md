```elixir
defmodule MyApp.ExternalServicesRegisterHttp do
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder

  def register_customers_api(token) do
    Cratis.Chronicle.ExternalServices.register("CustomersApi", fn builder ->
      builder
      |> DefinitionBuilder.http("https://api.example.com")
      |> DefinitionBuilder.with_bearer_token(token)
      |> DefinitionBuilder.allow_writes()
      |> DefinitionBuilder.http_put_upsert("PutCustomer", "/customers/{key}")
      |> DefinitionBuilder.http_delete_remove("DeleteCustomer", "/customers/{key}", body: :empty)
      |> DefinitionBuilder.http_get_read("GetCustomer", "/customers/{key}", body: :empty)
    end)
  end
end
```
