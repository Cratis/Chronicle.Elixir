```elixir
defmodule MyApp.Compliance.Client.CombiningPersonName do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

defmodule MyApp.Compliance.Client.CombiningEmailAddress do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

defmodule MyApp.Compliance.Client.CustomerRegistered do
  use Cratis.Chronicle.Events.EventType, id: "compliance-client-customer-registered"

  schema do
    field :name, MyApp.Compliance.Client.CombiningPersonName, default: %MyApp.Compliance.Client.CombiningPersonName{}
    field :email, MyApp.Compliance.Client.CombiningEmailAddress, default: %MyApp.Compliance.Client.CombiningEmailAddress{}
    field :phone_number, :string, pii: true
    field :country, :string
  end

  # name and email are encrypted via their concept types; phone_number is
  # encrypted via this property-level annotation; country stays plaintext.
end
```
