```elixir title="Read models"
defmodule MyApp.ReadModels.DecEventContextUserActivity do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :user_id, :string
    field :last_login, :string
    field :last_activity, :string
  end
end

defmodule MyApp.ReadModels.DecEventContextAuditEntry do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :event_id, :string
    field :occurred_at, :string
    field :correlation_id, :string
    field :action_type, :string
    field :user_id, :string
  end
end
```
