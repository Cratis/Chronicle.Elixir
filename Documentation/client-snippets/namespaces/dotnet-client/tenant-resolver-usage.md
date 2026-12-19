```elixir
defmodule MyApp.TenantReadModels do
  alias Cratis.Chronicle.ReadModels

  # Pass the namespace from the application's authorized tenant context on each operation.
  def get_book(%{namespace: namespace}, book_id) when is_binary(namespace) and namespace != "" do
    ReadModels.get_instance_by_id(MyApp.ReadModels.GetStartedBook, book_id, namespace: namespace)
  end
end
```
