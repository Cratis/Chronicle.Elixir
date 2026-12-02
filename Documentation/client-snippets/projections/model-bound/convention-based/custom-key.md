```elixir title="Custom key"
defmodule MyApp.Events.ConventionUserRegisteredWithKey do
  use Cratis.Chronicle.Events.EventType, id: "convention-user-registered-with-key-v1"

  schema do
    field :user_id, :string
    field :name, :string
    field :email, :string
  end
end

defmodule MyApp.ReadModels.ConventionUserById do
  use Cratis.Chronicle.ReadModels.ReadModel

  alias MyApp.Events.ConventionUserRegisteredWithKey

  schema do
    field :name, :string
    field :email, :string
  end

  @impl true
  def define(projection) do
    projection
    |> from(ConventionUserRegisteredWithKey, key: :user_id)
  end
end
```
