# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Reducers.HandlerTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Connections.Lifecycle
  alias Cratis.Chronicle.Reducers.Handler

  defmodule MyEvent do
    use Cratis.Chronicle.Events.EventType, id: "my-event"

    schema do
      field :amount, :string, default: nil
    end
  end

  defmodule MyReadModel do
    use Cratis.Chronicle.ReadModels.ReadModel

    schema do
      field :total, :string, default: nil
    end
  end

  defmodule MyEventV2 do
    use Cratis.Chronicle.Events.EventType, id: "my-event", generation: 2

    schema do
      field :amount, :string, default: nil
    end
  end

  defmodule TestReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}

    def reduce(%MyEvent{} = event, model, _context),
      do: %{model | total: model.total + event.amount}
  end

  defmodule PinnedReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel, generation_delivery: :pinned

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}
  end

  defmodule DefaultDeliveryReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}
  end

  defmodule AmbiguousPinReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel, generation_delivery: :pinned

    @impl true
    def reduce(%MyEvent{}, model, _context), do: model
    def reduce(%MyEventV2{}, model, _context), do: model
  end

  defmodule ReplayAwareReducer do
    use Cratis.Chronicle.Reducers.Reducer, model: MyReadModel

    @receiver_name :reducer_handler_replay_test_receiver

    @impl true
    def reduce(%MyEvent{} = event, nil, _context), do: %MyReadModel{total: event.amount}

    @impl true
    def on_replay_begin, do: notify(:replay_begin)

    @impl true
    def on_replay_end, do: notify(:replay_end)

    @impl true
    def on_partition_replay_begin(partition), do: notify({:partition_replay_begin, partition})

    @impl true
    def on_partition_replay_end(partition), do: notify({:partition_replay_end, partition})

    defp notify(message) do
      case Process.whereis(@receiver_name) do
        nil -> :ok
        pid -> send(pid, message)
      end
    end
  end

  setup do
    {:ok, lifecycle} = Lifecycle.start_link([])
    test = self()

    establish_fun = fn _state, connection_id ->
      send(test, {:established, connection_id})
      {:ok, :fake_stream, nil}
    end

    {:ok, handler} =
      Handler.start_link(
        module: TestReducer,
        connection: :unused,
        event_store: "test",
        namespace: "Default",
        lifecycle: lifecycle,
        establish_fun: establish_fun
      )

    %{lifecycle: lifecycle, handler: handler}
  end

  test "status redacts the live stream credential and headers", %{handler: handler} do
    secret = "reducer-private-key-#{System.unique_integer([:positive])}"

    stream = %GRPC.Client.Stream{
      channel: %GRPC.Channel{
        cred: GRPC.Credential.new(ssl: [key: {:PrivateKeyInfo, secret}]),
        headers: [{"api-key", "reducer-api-secret"}]
      }
    }

    :sys.replace_state(handler, &%{&1 | stream: stream})
    status = :sys.get_status(handler) |> inspect(limit: :infinity)
    refute status =~ secret
    refute status =~ "reducer-api-secret"
    assert status =~ "open"

    formatted =
      Handler.format_status(%{state: :sys.get_state(handler), message: stream, log: [stream]})
      |> inspect(limit: :infinity)

    refute formatted =~ secret
    refute formatted =~ "reducer-api-secret"
  end

  test "unexpected calls do not expose a stream's credential in crash logs", %{handler: handler} do
    secret = "reducer-stream-secret"
    :sys.replace_state(handler, &%{&1 | stream: %{credential: secret}})
    Process.flag(:trap_exit, true)

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        monitor = Process.monitor(handler)
        assert catch_exit(GenServer.call(handler, :unexpected_call))
        assert_receive {:DOWN, ^monitor, :process, ^handler, _}, 2_000
        Logger.flush()
      end)

    assert log =~ "handle_call/3"
    refute log =~ secret
  end

  test "does not register on :connected alone", %{lifecycle: lifecycle, handler: handler} do
    Lifecycle.connected(lifecycle, "conn-1")
    _ = Lifecycle.phase(lifecycle)
    refute_receive {:established, _}, 100
    assert :sys.get_state(handler).stream == nil
  end

  test "registers the observation stream on :registered with the connection id", %{
    lifecycle: lifecycle,
    handler: handler
  } do
    Lifecycle.connected(lifecycle, "conn-1")
    Lifecycle.registered(lifecycle)

    assert_receive {:established, "conn-1"}, 1_000
    assert :sys.get_state(handler).stream == :fake_stream
  end

  test "tears the stream down on :disconnected", %{lifecycle: lifecycle, handler: handler} do
    Lifecycle.connected(lifecycle, "conn-1")
    Lifecycle.registered(lifecycle)
    assert_receive {:established, "conn-1"}, 1_000

    Lifecycle.disconnected(lifecycle)
    _ = Lifecycle.phase(lifecycle)
    assert :sys.get_state(handler).stream == nil
  end

  test "stops the response processes of a stream it tears down" do
    {:ok, lifecycle} = Lifecycle.start_link([])
    test = self()

    # Runs in the handler, which the adapter links a stream's response process to.
    establish_fun = fn _state, _connection_id ->
      {:ok, response_process} =
        GRPC.Client.Adapters.Mint.StreamResponseProcess.start_link(%GRPC.Client.Stream{}, false)

      send(test, {:established, response_process})
      {:ok, :fake_stream, nil, [response_process]}
    end

    {:ok, _handler} =
      Handler.start_link(
        module: TestReducer,
        connection: :unused,
        event_store: "test",
        namespace: "Default",
        lifecycle: lifecycle,
        establish_fun: establish_fun
      )

    Lifecycle.connected(lifecycle, "conn-1")
    Lifecycle.registered(lifecycle)
    assert_receive {:established, response_process}, 1_000
    monitor = Process.monitor(response_process)

    Lifecycle.disconnected(lifecycle)

    assert_receive {:DOWN, ^monitor, :process, ^response_process, _}, 1_000
  end

  test "re-registers with a fresh connection id after reconnect", %{lifecycle: lifecycle} do
    Lifecycle.connected(lifecycle, "conn-1")
    Lifecycle.registered(lifecycle)
    assert_receive {:established, "conn-1"}, 1_000

    Lifecycle.disconnected(lifecycle)
    Lifecycle.connected(lifecycle, "conn-2")
    Lifecycle.registered(lifecycle)
    assert_receive {:established, "conn-2"}, 1_000
  end

  describe "replay lifecycle" do
    setup %{lifecycle: lifecycle} do
      Process.register(self(), :reducer_handler_replay_test_receiver)
      establish_fun = fn _state, _connection_id -> {:ok, :fake_stream, nil} end

      {:ok, handler} =
        Handler.start_link(
          module: ReplayAwareReducer,
          connection: :unused,
          event_store: "test",
          namespace: "Default",
          lifecycle: lifecycle,
          establish_fun: establish_fun
        )

      Lifecycle.connected(lifecycle, "conn-1")
      Lifecycle.registered(lifecycle)
      %{handler: handler}
    end

    test "invokes on_replay_begin/0 and on_replay_end/0 without sending a ReducerResult", %{
      handler: handler
    } do
      send(handler, {:reduce_operation, %{Partition: "", ReplayState: :BeginReplay}})
      assert_receive :replay_begin, 1_000

      send(handler, {:reduce_operation, %{Partition: "", ReplayState: :EndReplay}})
      assert_receive :replay_end, 1_000
    end

    test "invokes on_partition_replay_begin/1 and on_partition_replay_end/1 with the partition",
         %{
           handler: handler
         } do
      send(
        handler,
        {:reduce_operation, %{Partition: "account-1", ReplayState: :BeginReplayPartition}}
      )

      assert_receive {:partition_replay_begin, "account-1"}, 1_000

      send(
        handler,
        {:reduce_operation, %{Partition: "account-1", ReplayState: :EndReplayPartition}}
      )

      assert_receive {:partition_replay_end, "account-1"}, 1_000
    end
  end

  describe "generation delivery" do
    test "sends Compatibility by default" do
      {:ok, lifecycle} = Lifecycle.start_link([])
      establish_fun = fn _state, _connection_id -> {:ok, :fake_stream, nil} end

      {:ok, handler} =
        Handler.start_link(
          module: TestReducer,
          connection: :unused,
          event_store: "test",
          namespace: "Default",
          lifecycle: lifecycle,
          establish_fun: establish_fun
        )

      assert :sys.get_state(handler).generation_delivery == :compatibility
    end

    test "sends Pinned when the reducer opts in" do
      {:ok, lifecycle} = Lifecycle.start_link([])
      establish_fun = fn _state, _connection_id -> {:ok, :fake_stream, nil} end

      {:ok, handler} =
        Handler.start_link(
          module: PinnedReducer,
          connection: :unused,
          event_store: "test",
          namespace: "Default",
          lifecycle: lifecycle,
          establish_fun: establish_fun
        )

      assert :sys.get_state(handler).generation_delivery == :pinned
    end

    test "applies the client-wide default when the reducer doesn't set its own" do
      {:ok, lifecycle} = Lifecycle.start_link([])
      establish_fun = fn _state, _connection_id -> {:ok, :fake_stream, nil} end

      {:ok, handler} =
        Handler.start_link(
          module: DefaultDeliveryReducer,
          connection: :unused,
          event_store: "test",
          namespace: "Default",
          lifecycle: lifecycle,
          establish_fun: establish_fun,
          event_generation_delivery: :pinned
        )

      assert :sys.get_state(handler).generation_delivery == :pinned
    end

    test "the reducer's own option wins over the client-wide default" do
      {:ok, lifecycle} = Lifecycle.start_link([])
      establish_fun = fn _state, _connection_id -> {:ok, :fake_stream, nil} end

      {:ok, handler} =
        Handler.start_link(
          module: PinnedReducer,
          connection: :unused,
          event_store: "test",
          namespace: "Default",
          lifecycle: lifecycle,
          establish_fun: establish_fun,
          event_generation_delivery: :compatibility
        )

      assert :sys.get_state(handler).generation_delivery == :pinned
    end

    test "a pinned reducer handling two generations of one event type id raises on start" do
      Process.flag(:trap_exit, true)

      assert {:error,
              {%Cratis.Chronicle.Observers.MultipleGenerationsOfEventTypeInObserver{
                 event_type_id: "my-event"
               }, _stack}} =
               Handler.start_link(
                 module: AmbiguousPinReducer,
                 connection: :unused,
                 event_store: "test",
                 namespace: "Default"
               )
    end

    test "build_registration/2 encodes Pinned" do
      state = %{
        module: PinnedReducer,
        model_module: MyReadModel,
        event_type_map: %{"my-event" => MyEvent},
        event_store: "store",
        namespace: "Default",
        default_sink_type_id: "MongoDB",
        generation_delivery: :pinned
      }

      message = Handler.build_registration(state, "connection-1")
      reducer = message."Content"."Value0"."Reducer"
      assert reducer."GenerationDelivery" == :Pinned
    end

    test "build_registration/2 encodes Compatibility" do
      state = %{
        module: TestReducer,
        model_module: MyReadModel,
        event_type_map: %{"my-event" => MyEvent},
        event_store: "store",
        namespace: "Default",
        default_sink_type_id: "MongoDB",
        generation_delivery: :compatibility
      }

      message = Handler.build_registration(state, "connection-1")
      reducer = message."Content"."Value0"."Reducer"
      assert reducer."GenerationDelivery" == :Compatibility
    end
  end

  describe "build_registration/2" do
    setup do
      state = %{
        module: TestReducer,
        model_module: MyReadModel,
        event_type_map: %{"my-event" => MyEvent},
        event_store: "store",
        namespace: "Default",
        default_sink_type_id: "MongoDB",
        generation_delivery: :compatibility
      }

      %{message: Handler.build_registration(state, "connection-1")}
    end

    test "builds a registration the generated contracts can encode", %{message: message} do
      encoded = message.__struct__.encode(message)

      assert byte_size(encoded) > 0
    end

    test "registers the reducer for its read model and event types", %{message: message} do
      reducer = message."Content"."Value0"."Reducer"

      assert reducer."ReducerId" == TestReducer.__chronicle_reducer__(:id)
      assert reducer."ReadModel" == MyReadModel.__chronicle_read_model__(:id)
      assert [%{EventType: %{Id: "my-event"}}] = reducer."EventTypes"
    end
  end

  describe "sending a result fails" do
    setup %{lifecycle: lifecycle} do
      test = self()

      establish_fun = fn _state, connection_id ->
        send(test, {:failing_handler_established, connection_id})
        {:ok, :fake_stream, nil}
      end

      {:ok, handler} =
        Handler.start_link(
          module: TestReducer,
          connection: :unused,
          event_store: "test",
          namespace: "Default",
          lifecycle: lifecycle,
          establish_fun: establish_fun,
          send_fun: fn _stream, _result -> exit({:timeout, {GenServer, :call, []}}) end
        )

      Lifecycle.connected(lifecycle, "conn-1")
      Lifecycle.registered(lifecycle)
      assert_receive {:failing_handler_established, "conn-1"}, 1_000
      %{handler: handler}
    end

    test "keeps the handler running and reopens its stream", %{handler: handler} do
      monitor = Process.monitor(handler)

      ExUnit.CaptureLog.capture_log(fn ->
        send(handler, {:reduce_operation, %{Partition: "account-1", Events: []}})
        # The stream is torn down and reopened after the reconnect delay.
        assert_receive {:failing_handler_established, "conn-1"}, 3_000
      end)

      refute_received {:DOWN, ^monitor, :process, ^handler, _}
      assert Process.alive?(handler)
    end
  end

  test "the handler keeps its client, which names the multiplexed observation channel" do
    {:ok, handler} =
      Handler.start_link(
        module: TestReducer,
        client: :my_client,
        connection: :unused,
        event_store: "test",
        namespace: "Default",
        establish_fun: fn _state, _connection_id -> {:ok, :fake_stream, nil} end
      )

    assert :sys.get_state(handler).client == :my_client
  end
end
