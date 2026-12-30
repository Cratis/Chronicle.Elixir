```elixir
defmodule MyApp.Events.ConstraintsDeclarativeUniqueEventLogInvitationSent do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-unique-event-log-invitation-sent"

  # InvitationSent is also forwarded to the outbox. Scope the constraint to the event log
  # so the forwarded copy does not claim the email in the outbox's own index.
  unique :email, name: "ConstraintsDeclarativeUniqueEventLogInvitationEmail", event_sequences: "event-log"

  schema do
    field :email, :string
  end
end

defmodule MyApp.Events.ConstraintsDeclarativeUniqueEventLogInvitationRevoked do
  use Cratis.Chronicle.Events.EventType, id: "constraints-declarative-unique-event-log-invitation-revoked"

  remove_constraint "ConstraintsDeclarativeUniqueEventLogInvitationEmail"

  schema do
  end
end
```
