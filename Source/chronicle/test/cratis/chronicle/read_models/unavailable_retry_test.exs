# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReadModels.UnavailableRetryTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Client
  alias Cratis.Chronicle.Connections.Connection

  alias Cratis.Chronicle.Contracts.ReadModels.{
    GetAllInstancesRequest,
    GetAllInstancesResponse,
    GetInstanceByKeyRequest,
    GetInstanceByKeyResponse,
    GetInstancesRequest,
    GetInstancesResponse
  }

  alias Cratis.Chronicle.Contracts.Sequences.AppendRequest
  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.ReadModels
  alias Cratis.Chronicle.ReadModels.Resilience

  defmodule Model do
    use Cratis.Chronicle.ReadModels.ReadModel, id: "retry-model"

    schema do
      field :id, :string
    end
  end

  defmodule Event do
    use Cratis.Chronicle.Events.EventType, id: "retry-event"

    schema do
      field :name, :string
    end
  end

  defmodule Adapter do
    def send_request(stream, encoded, _opts) do
      request = encoded |> IO.iodata_to_binary() |> stream.request_mod.decode()
      GRPC.Client.Stream.put_payload(stream, :request, request)
    end

    def receive_data(%{channel: %{adapter_payload: payload}} = stream, opts) do
      send(payload.owner, {:attempt, stream.payload.request, opts[:timeout]})

      Agent.get_and_update(payload.clock, fn %{replies: [{reply, elapsed} | rest]} = state ->
        {reply, %{state | now: state.now + elapsed, replies: rest}}
      end)
    end
  end

  setup do
    clock = start_supervised!({Agent, fn -> %{now: 0, replies: []} end})
    owner = self()

    channel = %GRPC.Channel{
      adapter: Adapter,
      adapter_payload: %{conn_pid: clock, clock: clock, owner: owner}
    }

    connection =
      start_supervised!(
        {Connection,
         connection_string:
           "chronicle://localhost:35000?skipCompatibilityCheck=true&disableTls=true",
         connect_fun: fn _, _ -> {:ok, channel} end,
         disconnect_fun: fn _ -> :ok end}
      )

    :ok = Connection.connect(connection)
    config = %{connection: connection, event_store: "store", namespace: "namespace"}
    :persistent_term.put({Client, owner}, config)
    on_exit(fn -> :persistent_term.erase({Client, owner}) end)

    wait = fn delay ->
      Agent.update(clock, &%{&1 | now: &1.now + delay})
      send(owner, {:waited, delay})
    end

    %{channel: channel, config: config, clock: clock, opts: [client: owner], wait: wait}
  end

  test "retries an unavailable read with backoff and returns the result", ctx do
    # grpc 1.1 drops trailers on error: a valid or malformed hint is indistinguishable
    # from a missing one by the time the client sees the error.
    response = %GetInstanceByKeyResponse{ReadModel: ~s({"id":"entry"})}
    respond(ctx, [{unavailable(), 100}, {{:ok, response}, 0}])

    assert read(ctx) == {:ok, response}
    assert_received {:attempt, %GetInstanceByKeyRequest{}, 10_000}
    assert_received {:waited, delay}
    assert delay in 800..1_200
    remaining = 9_900 - delay
    assert_received {:attempt, %GetInstanceByKeyRequest{}, ^remaining}
    refute_received {:attempt, _, _}
  end

  for {rpc, request, response} <- [
        {:get_all_instances, GetAllInstancesRequest, GetAllInstancesResponse},
        {:get_instances, GetInstancesRequest, GetInstancesResponse}
      ] do
    test "retries an unavailable #{rpc}", ctx do
      response = struct(unquote(response))
      respond(ctx, [{unavailable(), 0}, {{:ok, response}, 0}])

      assert read(ctx, ctx.wait, {unquote(rpc), struct(unquote(request))}) == {:ok, response}
      assert_received {:attempt, %unquote(request){}, _}
      assert_received {:attempt, %unquote(request){}, _}
      refute_received {:attempt, _, _}
    end
  end

  test "gives a read its full timeout again after waiting for its reducer", ctx do
    settle = {:error, %GRPC.RPCError{status: 2, message: "reducer is not connected"}}
    response = %GetInstanceByKeyResponse{ReadModel: ~s({"id":"entry"})}
    respond(ctx, [{settle, 9_900}, {unavailable(), 0}, {{:ok, response}, 0}])

    assert read(ctx) == {:ok, response}
    assert_received {:attempt, %GetInstanceByKeyRequest{}, 10_000}
    assert_received {:attempt, %GetInstanceByKeyRequest{}, 10_000}
    assert_received {:waited, 250}
    assert_received {:waited, delay}
    remaining = 10_000 - delay
    assert_received {:attempt, %GetInstanceByKeyRequest{}, ^remaining}
  end

  test "gives up after five attempts and returns the last unavailable error", ctx do
    last_error = unavailable("fifth attempt")
    respond(ctx, List.duplicate({unavailable(), 0}, 4) ++ [{last_error, 0}])

    assert read(ctx) == last_error

    for _ <- 1..5 do
      assert_received {:attempt, %GetInstanceByKeyRequest{}, _}
    end

    refute_received {:attempt, _, _}
  end

  test "does not restart the attempt count after the reducer settling retry", ctx do
    settle = {:error, %GRPC.RPCError{status: 2, message: "reducer is not connected"}}
    last_error = unavailable("fifth attempt")
    respond(ctx, [{settle, 0}] ++ List.duplicate({unavailable(), 0}, 3) ++ [{last_error, 0}])

    assert read(ctx) == last_error
    assert_received {:waited, 250}

    for _ <- 1..5 do
      assert_received {:attempt, %GetInstanceByKeyRequest{}, _}
    end

    refute_received {:attempt, _, _}
  end

  test "exiting the caller during backoff stops further attempts", ctx do
    respond(ctx, [{unavailable(), 0}])
    supervisor = start_supervised!(Task.Supervisor)
    owner = self()

    caller =
      Task.Supervisor.async_nolink(supervisor, fn ->
        read(ctx, fn _delay ->
          send(owner, {:waiting, self()})

          receive do
            :resume -> :ok
          end
        end)
      end)

    assert_receive {:attempt, %GetInstanceByKeyRequest{}, _}
    assert_receive {:waiting, pid}
    assert pid == caller.pid
    assert Task.shutdown(caller, :brutal_kill) == nil
    refute Process.alive?(pid)
    refute_received {:attempt, _, _}
  end

  test "does not wait if the next retry would reach the deadline", ctx do
    error = unavailable()
    respond(ctx, [{error, 9_200}])

    assert read(ctx) == error
    assert_received {:attempt, %GetInstanceByKeyRequest{}, 10_000}
    refute_received {:waited, _}
    refute_received {:attempt, _, _}
  end

  test "returns a different status at once", ctx do
    error = {:error, %GRPC.RPCError{status: 7, message: "denied"}}
    respond(ctx, [{error, 0}])

    assert read(ctx) == error
    assert_received {:attempt, %GetInstanceByKeyRequest{}, 10_000}
    refute_received {:waited, _}
    refute_received {:attempt, _, _}
  end

  test "does not start another attempt after client disconnect", ctx do
    error = unavailable()
    respond(ctx, [{error, 0}])

    wait = fn _delay ->
      connection = ctx.config.connection
      ref = Process.monitor(connection)
      :ok = Connection.disconnect(connection)
      assert_receive {:DOWN, ^ref, :process, ^connection, :normal}
    end

    assert read(ctx, wait) == error
    assert_received {:attempt, %GetInstanceByKeyRequest{}, 10_000}
    refute_received {:attempt, _, _}
  end

  test "a session read that gets unavailable is sent once", ctx do
    error = unavailable()
    respond(ctx, [{error, 0}])

    assert ReadModels.get(Model, "entry", ctx.opts ++ [session_id: "session"]) == error
    assert_received {:attempt, %GetInstanceByKeyRequest{SessionId: "session"}, 10_000}
    refute_received {:attempt, _, _}
  end

  test "a session read still retries while its reducer connects", ctx do
    settle = {:error, %GRPC.RPCError{status: 2, message: "reducer is not connected"}}
    response = %GetInstanceByKeyResponse{ReadModel: ~s({"id":"entry"})}
    respond(ctx, [{settle, 0}, {{:ok, response}, 0}])

    assert ReadModels.get(Model, "entry", ctx.opts ++ [session_id: "session"]) ==
             {:ok, %Model{id: "entry"}}

    assert_received {:attempt, %GetInstanceByKeyRequest{SessionId: "session"}, 10_000}
    assert_received {:attempt, %GetInstanceByKeyRequest{SessionId: "session"}, 10_000}
    refute_received {:attempt, _, _}
  end

  test "an append that gets unavailable is sent once", ctx do
    error = unavailable()
    respond(ctx, [{error, 0}])

    assert EventLog.append("entry", %Event{name: "example"}, ctx.opts) == error
    assert_received {:attempt, %AppendRequest{}, _}
    refute_received {:attempt, _, _}
  end

  defp unavailable(message \\ "unavailable"),
    do: {:error, %GRPC.RPCError{status: 14, message: message}}

  defp respond(ctx, replies), do: Agent.update(ctx.clock, &%{&1 | replies: replies})

  defp read(ctx), do: read(ctx, ctx.wait)

  defp read(ctx, wait, call \\ {:get_instance_by_key, %GetInstanceByKeyRequest{}}) do
    Resilience.read(ctx.config, ctx.channel, call,
      now: fn -> Agent.get(ctx.clock, & &1.now) end,
      wait: wait
    )
  end
end
