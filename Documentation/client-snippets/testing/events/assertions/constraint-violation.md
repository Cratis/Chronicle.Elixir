```elixir
defmodule MyApp.Events.TestingAssertionsConstraintViolationAuthorRegistered do
  use Cratis.Chronicle.Events.EventType, id: "testing-assertions-constraint-violation-author-registered"

  schema do
    field :name, :string
  end

  unique(:name, name: "TestingAssertionsConstraintViolationUniqueAuthorName")
end

defmodule MyApp.TestingAssertionsConstraintViolationTest do
  use ExUnit.Case, async: true

  import Cratis.Chronicle.Testing.Assertions

  alias MyApp.Events.TestingAssertionsConstraintViolationAuthorRegistered

  test "a duplicate unique name reports the named constraint" do
    {:ok, client} =
      Cratis.Chronicle.Testing.start_supervised_client(
        event_types: [TestingAssertionsConstraintViolationAuthorRegistered]
      )

    on_exit(fn -> Cratis.Chronicle.Testing.stop_supervised_client(client) end)

    :ok =
      Cratis.Chronicle.EventSequences.EventLog.append(
        "author-#{System.unique_integer([:positive])}",
        %TestingAssertionsConstraintViolationAuthorRegistered{name: "Jane Smith"},
        client: client
      )

    result =
      Cratis.Chronicle.EventSequences.EventLog.append(
        "author-#{System.unique_integer([:positive])}",
        %TestingAssertionsConstraintViolationAuthorRegistered{name: "Jane Smith"},
        client: client
      )

    assert_constraint_violation(result, "TestingAssertionsConstraintViolationUniqueAuthorName")
  end
end
```
