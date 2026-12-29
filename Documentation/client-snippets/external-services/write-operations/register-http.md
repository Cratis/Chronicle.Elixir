```elixir
defmodule MyApp.ExternalServicesRegisterHttp do
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder

  def register_customers_api(token) do
    Cratis.Chronicle.ExternalServices.register("CustomersApi", fn builder ->
      builder
      |> DefinitionBuilder.http("https://api.example.com")
      |> DefinitionBuilder.with_bearer_token(token)
      |> DefinitionBuilder.allow_writes()
      |> DefinitionBuilder.http_upsert("PutCustomer", :put, "/customers/{key}")
      |> DefinitionBuilder.http_remove("DeleteCustomer", :delete, "/customers/{key}", body: :empty)
      |> DefinitionBuilder.http_read("GetCustomer", :get, "/customers/{key}", body: :empty)
    end)
  end
end
```
