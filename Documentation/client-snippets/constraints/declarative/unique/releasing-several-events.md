```elixir
defmodule MyApp.Events.ConstraintsUniqueSeveralInvitationSent do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-several-invitation-sent"
  schema do
    field :email_address, :string
  end
end

defmodule MyApp.Events.ConstraintsUniqueSeveralInvitationAccepted do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-several-invitation-accepted"
  schema do
  end
end

defmodule MyApp.Events.ConstraintsUniqueSeveralInvitationRevoked do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-several-invitation-revoked"
  schema do
  end
end

defmodule MyApp.Events.ConstraintsUniqueSeveralInvitationExpired do
  use Cratis.Chronicle.Events.EventType, id: "constraints-unique-several-invitation-expired"
  schema do
  end
end

defmodule MyApp.Constraints.ConstraintsUniqueSeveralInvitedAddress do
  use Cratis.Chronicle.Events.Constraint

  unique name: "ConstraintsUniqueSeveralInvitedAddress" do
    on MyApp.Events.ConstraintsUniqueSeveralInvitationSent, [:email_address]
    removed_with MyApp.Events.ConstraintsUniqueSeveralInvitationAccepted
    removed_with MyApp.Events.ConstraintsUniqueSeveralInvitationRevoked
    removed_with MyApp.Events.ConstraintsUniqueSeveralInvitationExpired
  end
end
```
