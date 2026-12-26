```elixir
defmodule MyApp.Events.ConstraintsModelBoundUniqueEventLogInvitationSent do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-event-log-invitation-sent"

  # InvitationSent is also forwarded to the outbox. Scope the constraint to the event log
  # so the forwarded copy does not claim the email in the outbox's own index.
  unique :email, name: "ConstraintsModelBoundUniqueEventLogInvitationEmail", event_sequences: "event-log"

  schema do
    field :email, :string
  end
end

defmodule MyApp.Events.ConstraintsModelBoundUniqueEventLogInvitationRevoked do
  use Cratis.Chronicle.Events.EventType, id: "constraints-model-bound-unique-event-log-invitation-revoked"

  remove_constraint "ConstraintsModelBoundUniqueEventLogInvitationEmail"

  schema do
  end
end
```
