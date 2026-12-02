```elixir
defmodule MyApp.Events.MemberLoansMemberRegistered do
  use Cratis.Chronicle.Events.EventType, id: "member-loans-member-registered"

  schema do
    field :name, :string
  end
end

defmodule MyApp.Events.MemberLoansLoanTaken do
  use Cratis.Chronicle.Events.EventType, id: "member-loans-loan-taken"

  schema do
    field :isbn, :string
  end
end

defmodule MyApp.Events.MemberLoansLoanReturned do
  use Cratis.Chronicle.Events.EventType, id: "member-loans-loan-returned"

  schema do
    field :isbn, :string
  end
end

defmodule MyApp.ReadModels.MemberLoans do
  use Cratis.Chronicle.ReadModels.ReadModel

  schema do
    field :id, :string
    field :active, :integer
  end

  @impl true
  def define(projection) do
    projection
    |> from(MyApp.Events.MemberLoansMemberRegistered, set: [id: :event_source_id])
    |> from(MyApp.Events.MemberLoansLoanTaken, add: [active: 1])
    |> from(MyApp.Events.MemberLoansLoanReturned, subtract: [active: 1])
  end
end

defmodule MyApp.MemberLoansTakeLoan do
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.ReadModels.{DecisionConflict, DecisionReads}
  alias MyApp.Events.MemberLoansLoanTaken
  alias MyApp.ReadModels.MemberLoans

  @max_active_loans 3

  def handle(member_id, isbn) do
    result =
      Cratis.Chronicle.decide(fn _unit_of_work ->
        {:ok, member} = DecisionReads.get(MemberLoans, member_id)

        case member.instance do
          nil ->
            :unknown_member

          %MemberLoans{active: active} when active >= @max_active_loans ->
            :limit_reached

          %MemberLoans{} ->
            :ok = EventLog.append(member_id, %MemberLoansLoanTaken{isbn: isbn})
            :taken
        end
      end)

    case result do
      {:ok, outcome} -> outcome
      # Another loan or return was appended for this member after the read. Nothing was appended.
      {:error, %DecisionConflict{}} -> :changed_concurrently
      {:error, _reason} -> :failed
    end
  end
end
```
