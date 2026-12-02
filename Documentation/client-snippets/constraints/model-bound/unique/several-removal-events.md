```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueSeveralInvitationAccepted do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-several-invitation-accepted"

  schema do
  end

  remove_constraint("UniqueInvitedEmail")
end

defmodule MyApp.Events.ConstraintsModelBoundUniqueSeveralInvitationRevoked do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-several-invitation-revoked"

  schema do
  end

  remove_constraint("UniqueInvitedEmail")
end

defmodule MyApp.Events.ConstraintsModelBoundUniqueSeveralInvitationExpired do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-several-invitation-expired"

  schema do
  end

  remove_constraint("UniqueInvitedEmail")
end
```
