```elixir
defmodule MyApp.CompatibilityCheckOptions do
  alias Cratis.Chronicle.Connections.ConnectionString

  def examples do
    # Omitted: compatibility is checked by default.
    %ConnectionString{skip_compatibility_check: false} =
      ConnectionString.parse("chronicle://localhost:35000")

    # Explicit false also keeps the check enabled.
    %ConnectionString{skip_compatibility_check: false} =
      ConnectionString.parse("chronicle://localhost:35000?skipCompatibilityCheck=false")

    # Set true only when the check should be skipped.
    %ConnectionString{skip_compatibility_check: true} =
      ConnectionString.parse("chronicle://localhost:35000?skipCompatibilityCheck=true")
  end
end
```
