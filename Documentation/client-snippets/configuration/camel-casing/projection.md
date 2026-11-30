```elixir
defmodule MyApp.Projections.CamelCasingUserProjection do
  use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.CamelCasingUser

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.CamelCasingUserRegistered,
      set: [
        first_name: :first_name,
        last_name: :last_name,
        email_address: :email_address,
        registration_date: :registration_date
      ]
    )
  end
end
```
