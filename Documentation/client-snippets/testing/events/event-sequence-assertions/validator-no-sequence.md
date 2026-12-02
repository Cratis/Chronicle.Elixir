```elixir
defmodule MyApp.Events.TestingSeqAssertValidatorAnyAuthorRegistered do
  use Cratis.Chronicle.Events.EventType, id: "testing-seq-assert-validator-any-author-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.TestingSeqAssertValidatorAnyBookAdded do
  use Cratis.Chronicle.Events.EventType, id: "testing-seq-assert-validator-any-book-added"

  schema do
    field :title, :string
  end
end

defmodule MyApp.TestingSeqAssertValidatorNoSequenceTest do
  use Cratis.Chronicle.Testing.Case,
    event_types: [MyApp.Events.TestingSeqAssertValidatorAnyAuthorRegistered, MyApp.Events.TestingSeqAssertValidatorAnyBookAdded]

  alias Cratis.Chronicle.EventSequences.EventLog
  alias MyApp.Events.{TestingSeqAssertValidatorAnyAuthorRegistered, TestingSeqAssertValidatorAnyBookAdded}

  test "the first event of the matching type carries the expected content", %{chronicle: client} do
    author_id = "author-#{System.unique_integer([:positive])}"

    :ok = EventLog.append(author_id, %TestingSeqAssertValidatorAnyBookAdded{title: "Clean Code"}, client: client)
    :ok = EventLog.append(author_id, %TestingSeqAssertValidatorAnyAuthorRegistered{name: "Jane Smith"}, client: client)

    # No sequence number: take the first event of the matching type.
    first =
      client
      |> Cratis.Chronicle.Testing.appended_events(author_id)
      |> Enum.find(&match?(%{event: %TestingSeqAssertValidatorAnyAuthorRegistered{}}, &1))

    assert %{event: %TestingSeqAssertValidatorAnyAuthorRegistered{name: "Jane Smith"}} = first
  end
end
```
