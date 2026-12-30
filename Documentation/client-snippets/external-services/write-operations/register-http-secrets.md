```elixir
defmodule MyApp.ExternalServicesRegisterHttpSecrets do
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder
  alias Cratis.Chronicle.Secrets

  def register_orders_api(api_key, client_secret, customer_id, customer_token) do
    # Store the secrets first: registering a service that names a secret that is not stored is refused.
    :ok = Secrets.set("orders-api-key", api_key)
    :ok = Secrets.set("orders-client-secret", client_secret)
    :ok = Secrets.set("customer-#{customer_id}-token", customer_token)

    Cratis.Chronicle.ExternalServices.register("OrdersApi", fn builder ->
      builder
      |> DefinitionBuilder.http("https://orders.example.com")
      |> DefinitionBuilder.allow_writes()
      |> DefinitionBuilder.http_put_upsert("PutOrder", "/orders/{key}",
        secret_headers: %{
          # The header value comes from the stored secret when the request is built.
          "X-Api-Key" => "orders-api-key",
          # {key} is the key of the instance, so every order is written with its own customer's token.
          "X-Customer-Token" => "customer-{key}-token"
        },
        # A body property takes its value from a secret the same way.
        secret_values: %{"client_secret" => "orders-client-secret"}
      )
      |> DefinitionBuilder.http_delete_remove("DeleteOrder", "/orders/{key}",
        body: :empty,
        secret_headers: %{"X-Api-Key" => "orders-api-key"}
      )
    end)
  end
end
```
