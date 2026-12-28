# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.WatchdogTest.FakeConnection do
  @moduledoc false

  use GenServer

  def start_link(test_pid), do: GenServer.start_link(__MODULE__, test_pid)

  @impl true
  def init(test_pid), do: {:ok, test_pid}

  @impl true
  def handle_cast(:reconnect, test_pid) do
    send(test_pid, :reconnect_requested)
    {:noreply, test_pid}
  end
end

defmodule Cratis.Chronicle.Connections.WatchdogTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Connections.{Lifecycle, Watchdog}
  alias Cratis.Chronicle.Connections.WatchdogTest.FakeConnection

  test "a registered client is left alone however long it has been" do
    assert Watchdog.decide(:registered, 0, 1_000_000, 100) == :ok
  end

  test "a client that is not registered is reconnected only after the limit" do
    assert Watchdog.decide(:connected, 1_000, 1_099, 100) == :ok
    assert Watchdog.decide(:connected, 1_000, 1_100, 100) == :reconnect
    assert Watchdog.decide(:disconnected, 0, 500, 100) == :reconnect
  end

  describe "running" do
    setup do
      {:ok, lifecycle} = Lifecycle.start_link([])
      {:ok, connection} = FakeConnection.start_link(self())
      %{lifecycle: lifecycle, connection: connection}
    end

    defp start_watchdog(context, unregistered_for) do
      start_supervised!(
        {Watchdog,
         lifecycle: context.lifecycle,
         connection: context.connection,
         unregistered_for: unregistered_for,
         check_every: 10}
      )
    end

    test "asks the connection to reconnect when the client never registers", context do
      start_watchdog(context, 60)

      assert_receive :reconnect_requested, 1_000
    end

    test "keeps asking, once per period, while the client stays unregistered", context do
      start_watchdog(context, 60)

      assert_receive :reconnect_requested, 1_000
      refute_receive :reconnect_requested, 30
      assert_receive :reconnect_requested, 1_000
    end

    test "leaves a client that registers alone", context do
      Lifecycle.connected(context.lifecycle, "connection")
      Lifecycle.registered(context.lifecycle)
      start_watchdog(context, 60)

      refute_receive :reconnect_requested, 250
    end

    test "reconnects a client that was registered and then lost its session", context do
      Lifecycle.connected(context.lifecycle, "connection")
      Lifecycle.registered(context.lifecycle)
      start_watchdog(context, 60)
      refute_receive :reconnect_requested, 120

      Lifecycle.disconnected(context.lifecycle)

      assert_receive :reconnect_requested, 1_000
    end

    test "does not reconnect a client that registers again in time", context do
      start_watchdog(context, 200)
      Lifecycle.connected(context.lifecycle, "connection")
      Lifecycle.registered(context.lifecycle)

      refute_receive :reconnect_requested, 400
    end
  end
end
