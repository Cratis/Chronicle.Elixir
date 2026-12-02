```elixir
defmodule MyApp.ReadModels.GetStartedBook do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :title, :string
    field :isbn, :string
    field :on_loan, :boolean
    field :borrowed_by, :string, default: nil
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.GetStartedBookAdded,
      set: [id: :event_source_id, title: :title, isbn: :isbn, on_loan: false]
    )
    |> from(MyApp.Events.GetStartedBookBorrowed, set: [on_loan: true, borrowed_by: :member_name])
    |> from(MyApp.Events.GetStartedBookReturned, set: [on_loan: false])
  end
end
```
