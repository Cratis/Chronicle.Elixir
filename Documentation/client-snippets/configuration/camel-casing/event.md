```elixir
defmodule MyApp.Events.CamelCasingUserRegistered do
  use Cratis.Chronicle.Events.EventType, id: "camel-casing-user-registered"

  schema do
    field :first_name, :string
    field :last_name, :string
    field :email_address, :string
    field :registration_date, :string
  end
end
```
