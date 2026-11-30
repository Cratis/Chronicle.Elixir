```elixir
defmodule MyApp.ReadModels.DecSetPropsAccount do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :account_number, :string
    field :customer_name, :string
    field :balance, :string
    field :is_active, :string
    field :opened_at, :string
    field :last_transaction, :string
  end
end
```
