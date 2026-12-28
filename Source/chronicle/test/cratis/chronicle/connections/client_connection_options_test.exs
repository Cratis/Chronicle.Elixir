# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.ClientConnectionOptionsTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Connections.{Session, Watchdog}

  defp children(opts) do
    name = :"connection_options_client_#{System.unique_integer([:positive])}"
    on_exit(fn -> :persistent_term.erase({Cratis.Chronicle.Client, name}) end)

    {:ok, {_flags, children}} =
      Cratis.Chronicle.Client.init(
        opts ++
          [
            name: name,
            discover: false,
            connection_string: "chronicle://u:p@localhost:1",
            drift_policy: :ignore
          ]
      )

    children
  end

  defp child(children, module) do
    Enum.find_value(children, fn
      %{id: ^module, start: {^module, :start_link, [opts]}} -> opts
      _ -> nil
    end)
  end

  describe "the session" do
    test "is given the session reset options of the client" do
      reset = [reset_on_lasting_refusal: false, refusal_threshold: 45_000]

      assert child(children(session_reset: reset), Session)[:session_reset] == reset
    end

    test "is given none when the client has none, leaving the defaults" do
      assert child(children([]), Session)[:session_reset] == nil
    end

    test "is given the keepalive timeout of the client" do
      assert child(children(keepalive_timeout: 9_000), Session)[:keepalive_timeout] == 9_000
    end
  end

  describe "the watchdog" do
    test "is not started unless the client asks for it" do
      assert child(children([]), Watchdog) == nil
      assert child(children(watchdog: false), Watchdog) == nil
    end

    test "is started with the connection and lifecycle of the client and its own options" do
      opts = child(children(watchdog: [unregistered_for: 60_000]), Watchdog)

      assert opts[:unregistered_for] == 60_000
      assert is_atom(opts[:connection])
      assert is_atom(opts[:lifecycle])
    end
  end
end
