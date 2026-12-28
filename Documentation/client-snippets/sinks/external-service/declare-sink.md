```elixir
defmodule MyApp.Sinks.DeclareSink.Customer do
  use Cratis.Chronicle.ReadModels.ReadModel,
    external_service_sink: [
      service: "CustomersApi",
      upsert: "PutCustomer",
      remove: "DeleteCustomer",
      read: "GetCustomer",
      replay: :allowed
    ]

  schema do
    field :id, :string, default: nil
    field :name, :string, default: nil
    field :email, :string, default: nil
  end
end
```
