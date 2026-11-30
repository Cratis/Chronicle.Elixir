```elixir
defmodule MyApp.Compliance.Pii.DateOfBirth do
  use Cratis.Chronicle.Concept, type: :string
  pii()
end

# The concept sits one level down, inside a value object that is not a concept.
defmodule MyApp.Compliance.Pii.VerifiedDateOfBirth do
  use Cratis.Chronicle.Schema

  schema do
    field :date_of_birth, MyApp.Compliance.Pii.DateOfBirth
    field :verified_by, :string
  end
end

# Chronicle still finds it: dateOfBirth.dateOfBirth is encrypted, verifiedBy is not.
defmodule MyApp.Compliance.Pii.ExpressVerification do
  use Cratis.Chronicle.Events.EventType, id: "pii-express-verification"
  schema do
    field :name, :string
    field :date_of_birth, MyApp.Compliance.Pii.VerifiedDateOfBirth, default: %MyApp.Compliance.Pii.VerifiedDateOfBirth{}
  end
end
```
