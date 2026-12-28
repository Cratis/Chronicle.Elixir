```elixir
defmodule MyApp.Sinks.DisallowReplay.Customer do
  use Cratis.Chronicle.ReadModels.ReadModel,
    external_service_sink: [
      service: "CustomersApi",
      upsert: "PutCustomer",
      read: "GetCustomer",
      replay: :disallowed
    ]

  schema do
    field :id, :string, default: nil
    field :name, :string, default: nil
    field :email, :string, default: nil
  end
end
```
