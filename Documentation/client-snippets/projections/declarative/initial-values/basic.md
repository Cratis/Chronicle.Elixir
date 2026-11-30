```elixir title="Initial values"
defmodule MyApp.Events.DecInitialValuesUserCreated do
  use Cratis.Chronicle.Events.EventType, id: "dec-initial-values-user-created"

  schema do
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.ReadModels.DecInitialValuesUserProfile do
  use Cratis.Chronicle.ReadModels.ReadModel

  # Elixir has no separate WithInitialValues builder call — the struct's own
  # defaults are captured as the projection's initial model state.
  schema do
    field :name, :string, default: "Unknown user"
    field :email, :string
    field :status, :string, default: "Inactive"
    field :created_at, :datetime, default: ~U[1970-01-01 00:00:00Z]
    field :last_login, :string
    field :login_count, :integer
    field :is_verified, :boolean
  end
end

defmodule MyApp.Projections.DecInitialValuesUserProfileProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.DecInitialValuesUserProfile

  alias MyApp.Events.DecInitialValuesUserCreated

  @impl true
  def define(projection) do
    projection
    |> from(DecInitialValuesUserCreated,
      set: [
        status: "$value(Active)",
        created_at: :occurred
      ]
    )
  end
end
```
