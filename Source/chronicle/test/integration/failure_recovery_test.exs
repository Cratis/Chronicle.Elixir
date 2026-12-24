# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

# Recovery of a failed event source against a real kernel. Opt in like the other integration
# tests: point CHRONICLE_INTEGRATION_CONNECTION_STRING at a development kernel and run
# `mix test --include integration`.
defmodule Cratis.Chronicle.Integration.FailureRecoveryTest do
  use ExUnit.Case, async: false

  alias Cratis.Chronicle.Client
  alias Cratis.Chronicle.EventSequences.EventLog

  @moduletag :integration

  defmodule SomethingHappened do
    use Cratis.Chronicle.Events.EventType, id: "recovery-something-happened"

    schema do
      field :name, :string
    end
  end

  # Fails the first delivery of "second" and handles everything else.
  defmodule FailsOnceReactor do
    use Cratis.Chronicle.Reactors.Reactor

    def handle(%SomethingHappened{name: name}, _context) do
      attempt = Agent.get_and_update(:recovery_attempts, &{&1[name] || 1, bump(&1, name)})
      send(:failure_recovery_it, {:delivered, name, attempt})
      if name == "second" and attempt == 1, do: {:error, :not_yet}, else: :ok
    end

    defp bump(attempts, name), do: Map.update(attempts, name, 2, &(&1 + 1))
  end

  setup do
    Process.register(self(), :failure_recovery_it)

    start_supervised!(%{
      id: :recovery_attempts,
      start: {Agent, :start_link, [fn -> %{} end, [name: :recovery_attempts]]}
    })

    connection_string = System.fetch_env!("CHRONICLE_INTEGRATION_CONNECTION_STRING")
    prefix = System.get_env("CHRONICLE_INTEGRATION_EVENT_STORE_PREFIX", "recovery-elixir")

    start_supervised!(
      {Client,
       name: :failure_recovery_client,
       connection_string: connection_string,
       event_store:
         "#{prefix}-#{System.system_time(:millisecond)}-#{System.unique_integer([:positive])}",
       discover: false,
       event_types: [SomethingHappened],
       reactors: [FailsOnceReactor]}
    )

    :ok = Client.await_registration(:failure_recovery_client, 60_000)
  end

  test "only the failed event is delivered again when an earlier event was already handled" do
    append("first")
    assert_receive {:delivered, "first", 1}, 15_000

    append("second")
    assert_receive {:delivered, "second", 1}, 15_000
    assert_receive {:delivered, "second", 2}, 60_000

    # An event after the recovery proves that nothing else of the event source is on its way.
    append("third")
    assert_receive {:delivered, "third", 1}, 60_000
    refute_received {:delivered, "first", _}
    refute_received {:delivered, "second", _}
  end

  defp append(name) do
    :ok =
      EventLog.append("recovery-source", %SomethingHappened{name: name},
        client: :failure_recovery_client
      )
  end
end
