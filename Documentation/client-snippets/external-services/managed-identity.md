```elixir
defmodule MyApp.ExternalServicesManagedIdentity do
  alias Cratis.Chronicle.ExternalServices
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder

  def register do
    # The Kernel acquires the token with its own identity, for the scope the operator approved.
    :ok =
      ExternalServices.register("OrdersApi", fn builder ->
        builder
        |> DefinitionBuilder.http("https://orders.example.com")
        |> DefinitionBuilder.with_managed_identity("api://<orders-application-id>/.default")
      end)

    # A user-assigned identity names its client id.
    :ok =
      ExternalServices.register("BillingApi", fn builder ->
        builder
        |> DefinitionBuilder.http("https://billing.example.com")
        |> DefinitionBuilder.with_managed_identity(
          "api://<billing-application-id>/.default",
          "<managed-identity-client-id>"
        )
      end)
  end
end
```
