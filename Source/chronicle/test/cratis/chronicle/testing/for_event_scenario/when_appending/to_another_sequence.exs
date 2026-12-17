# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

Code.require_file("../../given/accounts.exs", __DIR__)

defmodule Cratis.Chronicle.Testing.ForEventScenario.WhenAppending.ToAnotherSequence do
  use Cratis.Chronicle.Testing.EventScenario,
    event_types: Cratis.Chronicle.Testing.Given.Accounts.event_types(),
    lifecycle: :per_test

  alias Cratis.Chronicle.Testing.Given.Accounts.AccountOpened

  test "should report only the event appended to the other sequence", %{scenario: scenario} do
    appended = %AccountOpened{owner_name: "Grace"}

    scenario
    |> given_events("account-1", %AccountOpened{owner_name: "Ada"})
    |> given_events("account-2", %AccountOpened{owner_name: "Katherine"})
    |> append("account-3", appended, event_sequence_id: "archive")
    |> should_have_appended_exactly([appended])
  end
end
