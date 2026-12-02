```elixir
defmodule MyApp.ReadModels.ScenariosQueryBook do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :title, :string
    field :on_loan, :boolean
  end
end

defmodule MyApp.ScenariosQueryBookService do
  alias MyApp.ReadModels.ScenariosQueryBook

  def get_book(book_id) do
    Cratis.Chronicle.read_model(ScenariosQueryBook, book_id)
  end
end
```
