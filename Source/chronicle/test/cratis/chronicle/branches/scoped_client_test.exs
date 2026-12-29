# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Branches.ScopedClientTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Branches
  alias Cratis.Chronicle.Branches.{Branch, InvalidRehearsalName}
  alias Cratis.Chronicle.Contracts.Namespaces.EnsureNamespaceRequest
  alias Cratis.Chronicle.Registration.Coordinator

  defmodule Notifier do
    use Cratis.Chronicle.Reactors.Reactor
  end

  defmodule QuoteCalculator do
    use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: "Simulation"
  end

  defmodule Forecaster do
    use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: ["Forecast", "Simulation"]
  end

  defmodule Quote do
    defstruct [:price]
  end

  defmodule QuoteAlert do
    use Cratis.Chronicle.ReadModels.Reactor, model: Quote
  end

  defmodule QuoteChart do
    use Cratis.Chronicle.ReadModels.Reactor, model: Quote, runs_in_branch: "Simulation"
  end

  @reactors [Notifier, QuoteCalculator, Forecaster]
  @read_model_reactors [QuoteAlert, QuoteChart]

  defp start(opts) do
    {name, children} = start_children(opts)
    reactors = for %{id: {Cratis.Chronicle.Reactors.Handler, module}} <- children, do: module
    {Cratis.Chronicle.Client.config(name).namespace, reactors}
  end

  defp started_read_model_reactors(opts) do
    {_name, children} = start_children([read_model_reactors: @read_model_reactors] ++ opts)
    for %{id: {Cratis.Chronicle.ReadModels.Reactors.Handler, module}} <- children, do: module
  end

  defp start_children(opts) do
    name = :"scoped_client_#{System.unique_integer([:positive])}"
    on_exit(fn -> :persistent_term.erase({Cratis.Chronicle.Client, name}) end)

    {:ok, {_flags, children}} =
      Cratis.Chronicle.Client.init(
        opts ++
          [
            name: name,
            discover: false,
            namespace: "Default",
            reactors: @reactors,
            connection_string: "chronicle://u:p@localhost:1",
            drift_policy: :ignore
          ]
      )

    {name, children}
  end

  defp branch(name), do: %Branch{name: name, namespace: "Default~main~abcdefghij"}

  test "a reactor opts in for each branch name it lists" do
    assert Branches.runs_in?(QuoteCalculator, "Simulation")
    assert Branches.runs_in?(Forecaster, "Forecast")
    refute Branches.runs_in?(QuoteCalculator, "simulation")
    refute Branches.runs_in?(Notifier, "Simulation")
  end

  test "a reactor refuses a blank branch name when it compiles" do
    assert_raise ArgumentError, fn ->
      defmodule Blank do
        use Cratis.Chronicle.Reactors.Reactor, runs_in_branch: ""
      end
    end
  end

  test "only the read model reactors that opt in for the branch name run in a branch" do
    assert started_read_model_reactors(branch: branch("Simulation")) == [QuoteChart]
    assert started_read_model_reactors(branch: branch("Forecast")) == []
  end

  test "every read model reactor runs in production and in a rehearsal" do
    assert started_read_model_reactors([]) == @read_model_reactors
    assert started_read_model_reactors(rehearsal: "Staging") == @read_model_reactors
  end

  test "every reactor runs in production and in a rehearsal" do
    assert start([]) == {"Default", @reactors}
    assert start(rehearsal: "Staging") == {"Default~staging", @reactors}
  end

  test "only the reactors that opt in for the branch name run in a branch" do
    assert start(branch: branch("Simulation")) ==
             {"Default~main~abcdefghij", [QuoteCalculator, Forecaster]}

    assert start(branch: branch("Forecast")) == {"Default~main~abcdefghij", [Forecaster]}
  end

  test "no reactor runs in a branch namespace given without its branch" do
    assert start(namespace: "Default~main~abcdefghij") == {"Default~main~abcdefghij", []}
  end

  test "a client works in a valid rehearsal or a branch, not both" do
    assert_raise InvalidRehearsalName, fn -> start(rehearsal: "Main") end

    assert_raise ArgumentError, fn ->
      start(rehearsal: "Staging", branch: branch("Simulation"))
    end
  end

  describe "registration" do
    defmodule Interceptor do
      def call(stream, request, _next, opts) do
        send(Keyword.fetch!(opts, :owner), {:wire_request, request})
        {:ok, struct(stream.response_mod, IsAuthorized: true)}
      end
    end

    setup do
      channel = %GRPC.Channel{
        host: "scoped-client-test",
        port: 0,
        adapter_payload: %{conn_pid: self()},
        interceptors: [{Interceptor, [owner: self()]}]
      }

      %{channel: channel}
    end

    test "ensures a namespace of its own", %{channel: channel} do
      assert :ok = Coordinator.ensure_namespace(channel, "store", "Default")
      assert_received {:wire_request, %EnsureNamespaceRequest{Namespace: "Default"}}
    end

    test "leaves a rehearsal or branch namespace to the kernel", %{channel: channel} do
      assert :ok = Coordinator.ensure_namespace(channel, "store", "Default~staging")
      assert :ok = Coordinator.ensure_namespace(channel, "store", "Default~main~abcdefghij")
      refute_received {:wire_request, _}
    end
  end
end
