# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.CallDeadlineTest do
  use ExUnit.Case, async: false

  alias Cratis.Chronicle.Connections.CallDeadline
  alias Cratis.Chronicle.Contracts

  setup do
    on_exit(fn -> Application.delete_env(:cratis_chronicle, :call_deadline) end)
  end

  describe "a unary call" do
    test "has a minute unless the application says otherwise" do
      assert CallDeadline.opts(Contracts.Observation.Observers.Stub, :get_observers) == [
               timeout: 60_000
             ]

      assert CallDeadline.for_call(Contracts.Observation.Observers.Stub, :get_observers) == 60_000
    end

    test "takes the configured deadline" do
      Application.put_env(:cratis_chronicle, :call_deadline, 5_000)

      assert CallDeadline.opts(Contracts.Observation.Observers.Stub, :get_observers) == [
               timeout: 5_000
             ]
    end

    test "has none when the configured deadline is infinity" do
      Application.put_env(:cratis_chronicle, :call_deadline, :infinity)

      assert CallDeadline.opts(Contracts.Observation.Observers.Stub, :get_observers) == [
               timeout: :infinity
             ]
    end

    for bad <- [0, -1, 1.5, "60", nil] do
      test "refuses #{inspect(bad)} as the configured deadline" do
        Application.put_env(:cratis_chronicle, :call_deadline, unquote(bad))
        assert_raise ArgumentError, ~r/call deadline/, fn -> CallDeadline.default() end
      end
    end
  end

  describe "a long-running call" do
    test "has no deadline, however short the default is" do
      Application.put_env(:cratis_chronicle, :call_deadline, 1_000)

      for {stub, function} <- [
            {Contracts.Observation.Observers.Stub, :wait_for_completion},
            {Contracts.ReadModels.ReadModels.Stub, :register_many},
            {Contracts.Projections.Projections.Stub, :register},
            {Contracts.Sequences.EventSequences.Stub, :from_sequence_number},
            {Contracts.Sequences.EventSequences.Stub, :for_event_source_id_and_event_types},
            {Contracts.ReadModels.ReadModels.Stub, :get_all_instances}
          ] do
        assert CallDeadline.opts(stub, function) == [timeout: :infinity],
               "#{inspect(stub)}.#{function}"

        assert CallDeadline.for_call(stub, function) == :none
      end
    end

    test "is every call the .NET client exempts, and each one exists in the contracts" do
      known =
        for {service, rpc} <- contract_rpcs(), into: MapSet.new(), do: "/#{service}/#{rpc}"

      missing = CallDeadline.long_running() |> Enum.reject(&MapSet.member?(known, &1))
      assert missing == [], "not in the contracts: #{inspect(missing)}"
      assert MapSet.size(CallDeadline.long_running()) == 22
    end
  end

  describe "a streaming call" do
    test "keeps gRPC's own default, which is none" do
      assert CallDeadline.opts(Contracts.Clients.ConnectionService.Stub, :connect) == []
      assert CallDeadline.for_call(Contracts.Clients.ConnectionService.Stub, :connect) == :none
    end
  end

  test "an unknown call is left alone" do
    assert CallDeadline.opts(Contracts.Observation.Observers.Stub, :no_such_call) == []
  end

  # What the .NET client relies on, which a call site can forget: the gRPC default of ten seconds applies to a unary call that
  # names no `:timeout`. Every unary stub call in the client has to name one.
  describe "the client's call sites" do
    test "none of them falls back to gRPC's ten second default" do
      offenders =
        for file <- Path.wildcard("lib/**/*.ex"),
            file != "lib/cratis/chronicle/connections/call_deadline.ex",
            {stub, function, call} <- stub_calls(File.read!(file)),
            unary?(stub, function),
            not String.contains?(call, "CallDeadline.opts") and
              not String.contains?(call, "timeout:"),
            do: "#{file}: #{stub}.#{function}"

      assert offenders == []
    end
  end

  defp contract_rpcs do
    {:ok, modules} = :application.get_key(:cratis_chronicle_contracts, :modules)

    for module <- modules,
        List.last(Module.split(module)) == "Service",
        Code.ensure_loaded?(module),
        function_exported?(module, :__rpc_calls__, 0),
        {name, _request, _response, _options} <- module.__rpc_calls__(),
        do: {module.__meta__(:name), Atom.to_string(name)}
  end

  defp unary?(stub, function) do
    case resolve(stub) do
      nil -> false
      module -> CallDeadline.opts(module, function) != []
    end
  end

  # Call sites alias the stub (`Observers.Stub`), so find the contract module that ends the same way.
  defp resolve(stub) do
    suffix = String.split(stub, ".")
    {:ok, modules} = :application.get_key(:cratis_chronicle_contracts, :modules)

    Enum.find(modules, fn module -> Enum.take(Module.split(module), -length(suffix)) == suffix end)
  end

  # `{"Observers.Stub", :get_observers, "Observers.Stub.get_observers(channel, request)"}` for every stub call in `source`.
  defp stub_calls(source) do
    ~r/(?<![\w.])((?:[A-Z]\w*\.)*Stub)\.([a-z_]\w*)\(/
    |> Regex.scan(source, return: :index)
    |> Enum.flat_map(fn [{start, length}, {stub_start, stub_length}, {fun_start, fun_length}] ->
      stub = binary_part(source, stub_start, stub_length)
      function = binary_part(source, fun_start, fun_length)

      if String.starts_with?(stub, "GRPC") or function == "connect" do
        []
      else
        [{stub, String.to_atom(function), call_text(source, start + length)}]
      end
    end)
  end

  defp call_text(source, from) do
    rest = binary_part(source, from, byte_size(source) - from)
    {text, _} = take_balanced(rest, 1, [])
    text
  end

  defp take_balanced(<<char, rest::binary>>, depth, acc) when char in [?(, ?[, ?{],
    do: take_balanced(rest, depth + 1, [char | acc])

  defp take_balanced(<<char, rest::binary>>, 1, acc) when char in [?), ?], ?}],
    do: {acc |> Enum.reverse() |> List.to_string(), rest}

  defp take_balanced(<<char, rest::binary>>, depth, acc) when char in [?), ?], ?}],
    do: take_balanced(rest, depth - 1, [char | acc])

  defp take_balanced(<<char, rest::binary>>, depth, acc),
    do: take_balanced(rest, depth, [char | acc])

  defp take_balanced(<<>>, _depth, acc), do: {acc |> Enum.reverse() |> List.to_string(), ""}
end
