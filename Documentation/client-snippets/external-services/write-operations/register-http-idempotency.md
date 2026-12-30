```elixir
defmodule MyApp.ExternalServicesRegisterHttpIdempotency do
  alias Cratis.Chronicle.ExternalServices.DefinitionBuilder

  def register_orders_api do
    Cratis.Chronicle.ExternalServices.register("OrdersApi", fn builder ->
      builder
      |> DefinitionBuilder.http("https://orders.example.com")
      |> DefinitionBuilder.allow_writes()
      # A POST is not idempotent by its verb; the service honors the Idempotency-Key header, so say so.
      |> DefinitionBuilder.http_post_upsert("CreateOrder", "/orders/{key}", idempotency: :idempotent)
      # A DELETE is idempotent by its verb; this service appends to an audit trail, so it is not.
      |> DefinitionBuilder.http_delete_remove("CancelOrder", "/orders/{key}", idempotency: :not_idempotent)
      |> DefinitionBuilder.http_get_read("GetOrder", "/orders/{key}")
    end)
  end
end
```
