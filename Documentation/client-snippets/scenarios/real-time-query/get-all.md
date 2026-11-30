```elixir
defmodule MyApp.ReadModels.ScenariosQueryGetAllBook do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :title, :string
    field :on_loan, :boolean
  end
end

defmodule MyApp.ScenariosQueryOnLoanBooksService do
  alias MyApp.ReadModels.ScenariosQueryGetAllBook

  def get_on_loan do
    {:ok, books} = Cratis.Chronicle.all(ScenariosQueryGetAllBook)
    Enum.filter(books, & &1.on_loan)
  end
end
```
