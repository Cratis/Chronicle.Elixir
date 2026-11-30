```elixir
defmodule MyApp.Events.DecNotRewindableUserLoginAttempt do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-user-login-attempt"

  schema do
    field :user_id, :string
    field :succeeded, :boolean
  end
end

defmodule MyApp.Events.DecNotRewindablePermissionChange do
  use Cratis.Chronicle.Events.EventType, id: "dec-not-rewindable-permission-change"

  schema do
    field :user_id, :string
    field :permission, :string
  end
end

defmodule MyApp.ReadModels.DecNotRewindableSecurityAuditEntry do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :audited_at, :string
    field :sequence_number, :integer
  end
end

defmodule MyApp.Projections.DecNotRewindableSecurityAuditProjection do
  use Cratis.Chronicle.Projections.Projection,
    model: MyApp.ReadModels.DecNotRewindableSecurityAuditEntry,
    not_rewindable: true

  alias MyApp.Events.{DecNotRewindablePermissionChange, DecNotRewindableUserLoginAttempt}

  @impl true
  def define(projection) do
    projection
    |> from_every(set: [audited_at: :occurred, sequence_number: "$eventContext(SequenceNumber)"])
    |> from(DecNotRewindableUserLoginAttempt)
    |> from(DecNotRewindablePermissionChange)
  end
end
```
