```elixir
defmodule MyApp.Events.DecSetPropsCustomer do
  defstruct [:name, :email]
end

defmodule MyApp.Events.DecSetPropsAccountOpened do
  use Cratis.Chronicle.Events.EventType, id: "dec-set-props-account-opened"

  schema do
    field :number, :string
    field :owner, :string
    field :timestamp, :string
  end
end

defmodule MyApp.Events.DecSetPropsMoneyDeposited do
  use Cratis.Chronicle.Events.EventType, id: "dec-set-props-money-deposited"

  schema do
    field :amount, :string
    field :timestamp, :string
  end
end
```
