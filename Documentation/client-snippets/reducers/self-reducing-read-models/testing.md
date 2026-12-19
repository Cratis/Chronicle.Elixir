```elixir
defmodule SelfBalanceRecreationTest do
  use Cratis.Chronicle.Testing.ReadModelScenario,
    event_types: [SelfBalanceAdded, SelfBalanceCleared],
    reducers: [SelfAccountBalance]

  test "clearing a balance removes it until the next addition", %{scenario: scenario} do
    account_id = "account-42"

    given_events(scenario, account_id, [
      %SelfBalanceAdded{amount: 10},
      %SelfBalanceAdded{amount: 5}
    ])

    assert %SelfAccountBalance{balance: 15} = read_model(scenario, SelfAccountBalance, account_id)

    given_events(scenario, account_id, %SelfBalanceCleared{})
    assert read_model(scenario, SelfAccountBalance, account_id) == nil

    given_events(scenario, account_id, %SelfBalanceAdded{amount: 2})
    assert %SelfAccountBalance{balance: 2} = read_model(scenario, SelfAccountBalance, account_id)
  end
end
```
