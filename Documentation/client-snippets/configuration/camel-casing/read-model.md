```elixir
defmodule MyApp.ReadModels.CamelCasingUser do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :first_name, :string
    field :last_name, :string
    field :email_address, :string
    field :registration_date, :string
  end
end
```
