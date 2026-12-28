# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.CallDeadline do
  @moduledoc """
  The deadline of a unary call to the kernel.

  `GRPC.Stub` gives a unary call ten seconds when the caller names no `:timeout`, which is too short for the calls
  that register a client's artifacts or read a long history with a kernel that is busy or has a lot of state: the call fails with
  `deadline exceeded` and, for registration, the client starts over. The .NET client gives every unary call one minute and none
  to the calls whose duration the caller or the kernel owns. This does the same.

    * A unary call has `default/0` milliseconds, one minute unless `config :cratis_chronicle, call_deadline: ms` says otherwise
      (`:infinity` removes the default).
    * The calls in `long_running/0` have no deadline: waiting for observers, registering artifacts, seeding, reading the event
      log or a read model's whole history, and deleting an encryption key.
    * A streaming call has no deadline either, as `GRPC.Stub` does.

  `opts/2` is what a call site passes as the options of the stub call: `Stub.get_observers(channel, request, CallDeadline.opts(Stub, :get_observers))`.
  """

  # The full gRPC method names that never get the default deadline: the same list as the .NET client's `LongRunningCalls`.
  @long_running MapSet.new([
                  "/Cratis.Chronicle.Contracts.Observation.Observers/WaitForCompletion",
                  "/Cratis.Chronicle.Contracts.Observation.Observers/WaitForCaughtUp",
                  "/Cratis.Chronicle.Contracts.Host.Server/ResetKernelState",
                  "/Cratis.Chronicle.Contracts.EventTypes.EventTypes/RegisterEventTypes",
                  "/Cratis.Chronicle.Contracts.EventTypes.EventTypes/RegisterSingleEventType",
                  "/Cratis.Chronicle.Contracts.ReadModels.ReadModels/RegisterMany",
                  "/Cratis.Chronicle.Contracts.ReadModels.ReadModels/RegisterSingle",
                  "/Cratis.Chronicle.Contracts.ReadModels.ReadModels/GetInstanceByKey",
                  "/Cratis.Chronicle.Contracts.ReadModels.ReadModels/GetAllInstances",
                  "/Cratis.Chronicle.Contracts.Projections.Projections/Register",
                  "/Cratis.Chronicle.Contracts.Events.Constraints.Constraints/Register",
                  "/Cratis.Chronicle.Contracts.EventSources.EventSources/RegisterEventSources",
                  "/Cratis.Chronicle.Contracts.EventStores.EventStores/RegisterDeployment",
                  "/Cratis.Chronicle.Contracts.Occurrences.Occurrences/RegisterTriggers",
                  "/Cratis.Chronicle.Contracts.Seeding.EventSeeding/SeedEvents",
                  "/Cratis.Chronicle.Contracts.ReadModelExplorer.ReadModelExplorer/AllSnapshotsForReadModel",
                  "/Cratis.Chronicle.Contracts.Sequences.EventSequences/FromSequenceNumber",
                  "/Cratis.Chronicle.Contracts.Sequences.EventSequences/FromSequenceNumberWithErasedProperties",
                  "/Cratis.Chronicle.Contracts.Sequences.EventSequences/ForEventSourceIdAndEventTypes",
                  "/Cratis.Chronicle.Contracts.Sequences.EventSequences/ClosedStreams",
                  "/Cratis.Chronicle.Contracts.Compliance.Compliance/DeleteEncryptionKey",
                  "/Cratis.Chronicle.Contracts.Compliance.Compliance/DeleteEncryptionKeyWithCoverage"
                ])

  @default 60_000

  @typedoc "A deadline in milliseconds, or `:infinity`."
  @type deadline :: pos_integer() | :infinity

  @doc "The default deadline of a unary call, in milliseconds."
  @spec default() :: deadline()
  def default, do: validate!(Application.get_env(:cratis_chronicle, :call_deadline, @default))

  @doc "The full gRPC method names that have no default deadline."
  @spec long_running() :: MapSet.t(String.t())
  def long_running, do: @long_running

  @doc """
  The deadline of the unary call `function` of `stub` (`Cratis.Chronicle.Contracts.*.Stub`), `:none` for a call that has none by
  default (a streaming or long-running call).
  """
  @spec for_call(module(), atom()) :: deadline() | :none
  def for_call(stub, function) do
    case rpc(stub, function) do
      {:unary, path} -> if MapSet.member?(@long_running, path), do: :none, else: default()
      _ -> :none
    end
  end

  @doc """
  The options to give the stub call: `[timeout: deadline]`, or `[]` when the call keeps `GRPC.Stub`'s own default
  (a streaming call, which has none) or has no default deadline (a long-running one, which is given `:infinity`).
  """
  @spec opts(module(), atom()) :: keyword()
  def opts(stub, function) do
    case rpc(stub, function) do
      {:unary, path} ->
        [timeout: if(MapSet.member?(@long_running, path), do: :infinity, else: default())]

      _ ->
        []
    end
  end

  @doc "Raises unless `deadline` is a positive number of milliseconds or `:infinity`."
  @spec validate!(term()) :: deadline()
  def validate!(:infinity), do: :infinity
  def validate!(deadline) when is_integer(deadline) and deadline > 0, do: deadline

  def validate!(deadline),
    do:
      raise(
        ArgumentError,
        "the call deadline must be a positive number of milliseconds or :infinity, got: #{inspect(deadline)}"
      )

  # `{:unary, "/Service/Method"}` for a call with neither side streaming, `:streaming` for one that streams, `:unknown`.
  defp rpc(stub, function) do
    service = Module.concat(Module.split(stub) |> Enum.drop(-1))
    service = Module.concat(service, Service)

    with true <- Code.ensure_loaded?(service),
         {name, {_request, request_stream}, {_response, response_stream}, _options} <-
           find_rpc(service, function) do
      if request_stream or response_stream,
        do: :streaming,
        else: {:unary, "/" <> service.__meta__(:name) <> "/" <> Atom.to_string(name)}
    else
      _ -> :unknown
    end
  end

  defp find_rpc(service, function) do
    wanted = function |> Atom.to_string() |> Macro.camelize()

    Enum.find(service.__rpc_calls__(), fn {name, _request, _response, _options} ->
      Atom.to_string(name) == wanted
    end)
  end
end
