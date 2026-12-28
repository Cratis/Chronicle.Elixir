# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Reactors.Handler do
  @moduledoc false

  # GenServer that maintains a bidirectional gRPC stream with Chronicle for a
  # single reactor module. On start, it waits for the connection to be ready,
  # sends a registration message, then receives event batches and dispatches
  # them to the reactor module's handle/2 callback.
  #
  # When the stream ends, the handler opens it again after a jittered wait that
  # grows while streams keep ending without having worked (see
  # Cratis.Chronicle.Observers.ReconnectBackoff). When the kernel no longer knows the
  # client's connection id, the handler asks the session for a full reconnect
  # with a new connection id instead, and re-registers on the next :registered.

  use GenServer, restart: :permanent

  require Logger

  alias Cratis.Chronicle.Connections.{Connection, Lifecycle, Session, Status}
  alias Cratis.Chronicle.Reactors.Dispatch

  alias Cratis.Chronicle.Observers.{
    BatchFunctions,
    BatchRunner,
    ObservationStream,
    PageDeliveryOptions,
    ReconnectBackoff,
    StreamErrors,
    StreamReconnect
  }

  alias Cratis.Chronicle.Contracts.Observation.Reactors.{
    PageDelivery,
    Reactors,
    ReactorMessage,
    ReactorDefinition,
    RegisterReactor,
    EventTypeWithKeyExpression,
    ObserverFilters
  }

  alias Cratis.Chronicle.Contracts.Observation.Reactors.EventType, as: ProtoEventType

  alias Cratis.Chronicle.Contracts.Observation.Reactors.OneOf_RegisterReactor_ReactorResult,
    as: OneOf

  alias Cratis.Chronicle.Observers.GenerationDeliveryValidation

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts)
  end

  @impl true
  def init(opts) do
    module = Keyword.fetch!(opts, :module)
    client = Keyword.get(opts, :client, Cratis.Chronicle.Client)
    # Raises when an event type would reach more than one function, so a mixed-up reactor
    # never registers.
    functions = BatchFunctions.validate!(:reactor, module)
    event_type_modules = module.__chronicle_reactor__(:handles)

    generation_delivery =
      module.__chronicle_reactor__(:generation_delivery) ||
        Keyword.get(opts, :event_generation_delivery, :compatibility)

    if generation_delivery == :pinned do
      GenerationDeliveryValidation.validate!(event_type_modules)
    end

    event_type_map =
      Map.new(event_type_modules, fn et_module ->
        {et_module.__chronicle_event_type__(:id), et_module}
      end)

    state = %{
      module: module,
      client: client,
      connection: Keyword.fetch!(opts, :connection),
      lifecycle: Keyword.get(opts, :lifecycle),
      event_store: Keyword.fetch!(opts, :event_store),
      namespace: Keyword.fetch!(opts, :namespace),
      event_type_map: event_type_map,
      batch_functions: functions.batch,
      generation_delivery: generation_delivery,
      establish_fun: Keyword.get(opts, :establish_fun, &default_establish/2),
      send_fun: Keyword.get(opts, :send_fun, &ObservationStream.send_request/2),
      append_fun:
        Keyword.get(opts, :append_fun, fn operation ->
          Dispatch.default_append(operation, client)
        end),
      session_lost_fun:
        Keyword.get(opts, :session_lost_fun, fn connection_id ->
          Session.session_lost(Session.name_for(client), connection_id)
        end),
      connection_refused_fun:
        Keyword.get(opts, :connection_refused_fun, fn connection_id ->
          Session.connection_refused(Session.name_for(client), connection_id)
        end),
      send_after_fun: Keyword.get(opts, :send_after_fun, &Process.send_after(self(), &1, &2)),
      backoff:
        ReconnectBackoff.new(
          Keyword.get(opts, :observation_reconnect) || [],
          Keyword.take(opts, [:jitter_fun, :now_fun])
        ),
      connection_id: nil,
      stream: nil,
      response_processes: [],
      receiver_task: nil,
      reconnect_timer: nil
    }

    state = Map.merge(state, BatchRunner.init(opts))

    if state.lifecycle, do: Lifecycle.subscribe(state.lifecycle)

    {:ok, state}
  end

  @impl true
  def format_status(%{state: state} = status) do
    Status.redact(status,
      stream: if(state.stream, do: :open, else: nil),
      establish_fun: :redacted,
      send_fun: :redacted,
      append_fun: :redacted,
      session_lost_fun: :redacted,
      connection_refused_fun: :redacted,
      send_after_fun: :redacted
    )
  end

  @impl true
  def handle_call(_request, _from, _state) do
    raise FunctionClauseError, module: __MODULE__, function: :handle_call, arity: 3
  end

  @impl true
  def handle_cast(_message, _state) do
    raise FunctionClauseError, module: __MODULE__, function: :handle_cast, arity: 2
  end

  @impl true
  def handle_info({:chronicle_lifecycle, :registered, connection_id}, state) do
    state = teardown(%{state | connection_id: connection_id})
    {:noreply, establish(state)}
  end

  def handle_info({:chronicle_lifecycle, :connected, _connection_id}, state) do
    # Connected but not yet registered — wait for :registered before observing.
    {:noreply, state}
  end

  def handle_info({:chronicle_lifecycle, :disconnected, _connection_id}, state) do
    {:noreply, teardown(state)}
  end

  def handle_info({:reopen, ref}, state) do
    cond do
      # A timer that was cancelled or replaced after it had already fired.
      not StreamReconnect.current?(state, ref) -> {:noreply, state}
      registered?(state) -> {:noreply, establish(teardown(state))}
      # Not registered: the next :registered establishes the stream at once.
      true -> {:noreply, %{state | reconnect_timer: nil}}
    end
  end

  def handle_info({:event_batch, events_to_observe}, state),
    do: handle_info({:event_batch, events_to_observe, now_ms()}, state)

  # Batches for different partitions run concurrently, each partition's in order;
  # replay notifications keep their place relative to the batches around them.
  # A page that spans several partitions runs on its own.
  def handle_info({:event_batch, events_to_observe, received_at}, state) do
    partition = Map.get(events_to_observe, :Partition, "")
    state = %{state | backoff: ReconnectBackoff.stream_delivered(state.backoff)}

    state =
      case replay_state(events_to_observe) do
        :none ->
          BatchRunner.delivery(state, events_to_observe, received_at, hooks())

        signal when signal in [:begin_replay, :end_replay] ->
          BatchRunner.barrier(state, {:replay, signal, partition}, hooks())

        signal ->
          BatchRunner.inline(state, partition, {:replay, signal, partition}, hooks())
      end

    {:noreply, state}
  end

  def handle_info({:batch_finished, tag, outcome}, state) do
    case BatchRunner.finished(state, tag, outcome, hooks()) do
      {:ok, state} -> {:noreply, state}
      {:send_failed, state} -> {:noreply, StreamReconnect.schedule(teardown(state))}
    end
  end

  def handle_info({:stream_down, pid, reason}, %{receiver_task: %Task{pid: pid}} = state) do
    {:noreply, stream_ended(state, reason, "stream disconnected")}
  end

  # A stream that has already been replaced - its report was in flight while the
  # handler opened a new one. Acting on it would tear down the current stream.
  def handle_info({:stream_down, _pid, _reason}, state), do: {:noreply, state}

  def handle_info({:DOWN, _ref, :process, pid, reason}, %{receiver_task: %Task{pid: pid}} = state) do
    {:noreply, stream_ended(state, reason, "receiver task exited")}
  end

  def handle_info({:DOWN, monitor, :process, _pid, reason}, state) do
    case BatchRunner.down(state, monitor, reason, hooks()) do
      {:send_failed, state} -> {:noreply, StreamReconnect.schedule(teardown(state))}
      {_, state} -> {:noreply, state}
    end
  end

  def handle_info(_msg, state), do: {:noreply, state}

  # The kernel no longer knows this client's connection id. Retrying the same
  # stream with it can never work, so ask the session for a full reconnect with a
  # new connection id; the next :registered re-registers this reactor. Without a
  # lifecycle there is no :registered to wait for, so reopen the stream instead.
  defp stream_ended(state, reason, what) do
    case StreamErrors.classify(reason) do
      :session_lost when not is_nil(state.lifecycle) ->
        Logger.warning(
          "Reactor #{state.module} lost its kernel session, reconnecting the client: #{inspect(reason)}"
        )

        connection_id = state.connection_id
        state = teardown(state)
        state.session_lost_fun.(connection_id)
        state

      # The kernel refused this connection id. That can pass, so the stream is retried with the usual backoff; the session counts the
      # refusals and resets itself, with a new connection id, once they have lasted (see `Session.connection_refused/2`).
      :connection_refused when not is_nil(state.lifecycle) ->
        Logger.warning("Reactor #{state.module} was refused by the kernel: #{inspect(reason)}")
        connection_id = state.connection_id
        state = teardown(state)
        state.connection_refused_fun.(connection_id)
        StreamReconnect.schedule(state)

      # A CANCELLED status reaching the handler came from the server: the handler
      # kills its own receiver before it could report one. Unlike the .NET client,
      # which stops on a cancellation it caused, the stream is reopened.
      _ ->
        Logger.warning("Reactor #{state.module} #{what}: #{inspect(reason)}")
        StreamReconnect.schedule(teardown(state))
    end
  end

  # Opens the observation stream for the current connection id, returning the
  # updated state. On failure it schedules a stream-level reconnect.
  defp establish(state) do
    state = %{state | backoff: ReconnectBackoff.stream_opened(state.backoff)}

    case state.establish_fun.(state, state.connection_id) do
      {:ok, stream, task} ->
        %{state | stream: stream, receiver_task: task, reconnect_timer: nil}

      {:ok, stream, task, response_processes} ->
        %{
          state
          | stream: stream,
            response_processes: response_processes,
            receiver_task: task,
            reconnect_timer: nil
        }

      {:error, reason} ->
        Logger.warning("Reactor #{state.module} failed to register: #{inspect(reason)}")
        StreamReconnect.schedule(state)
    end
  end

  defp default_establish(state, connection_id) do
    case Connection.channel(state.connection) do
      {:ok, channel} ->
        registration = build_registration(state, connection_id)

        with {:ok, stream, response_processes} <-
               ObservationStream.open(
                 channel,
                 &Reactors.Stub.observe/1,
                 registration,
                 multiplexer(state),
                 :reactor
               ) do
          handler = self()
          task = Task.async(fn -> receive_loop(handler, stream) end)
          {:ok, stream, task, response_processes}
        end

      {:error, _} = error ->
        error
    end
  rescue
    e -> {:error, e}
  catch
    :exit, reason -> {:error, reason}
  end

  # The multiplexed observation channel of the client, when it runs one.
  defp multiplexer(%{client: client}),
    do: Cratis.Chronicle.Observers.Multiplexed.Channel.name_for(client)

  defp registered?(%{lifecycle: nil}), do: true
  defp registered?(%{lifecycle: lifecycle}), do: Lifecycle.phase(lifecycle) == :registered

  defp receive_loop(handler, stream) do
    case ObservationStream.recv(stream) do
      {:ok, reply_stream} ->
        Enum.each(reply_stream, fn
          {:ok, events_to_observe} ->
            # Stamped on arrival: the kernel's delivery deadline counts from here.
            send(handler, {:event_batch, events_to_observe, System.monotonic_time(:millisecond)})

          {:error, reason} ->
            send(handler, {:stream_down, self(), reason})
        end)

      {:error, reason} ->
        send(handler, {:stream_down, self(), reason})
    end
  end

  @doc false
  def build_registration(state, conn_id) do
    event_types =
      Enum.map(state.event_type_map, fn {id, module} ->
        struct(EventTypeWithKeyExpression,
          EventType:
            struct(ProtoEventType,
              Id: id,
              Generation: module.__chronicle_event_type__(:generation)
            ),
          Key: "$eventSourceId"
        )
      end)

    reactor_id = state.module.__chronicle_reactor__(:id)

    struct(ReactorMessage,
      Content:
        struct(OneOf,
          Value0:
            struct(RegisterReactor,
              ConnectionId: conn_id,
              EventStore: state.event_store,
              Namespace: state.namespace,
              # Opts in to pages; a kernel that predates them ignores the field.
              PageDelivery:
                PageDeliveryOptions.to_wire(
                  PageDelivery,
                  state.module.__chronicle_reactor__(:batch_size)
                ),
              Reactor:
                struct(ReactorDefinition,
                  ReactorId: reactor_id,
                  EventSequenceId: "event-log",
                  EventTypes: event_types,
                  IsReplayable: not once_only_class?(state.module),
                  IsNotReplayable: once_only_class?(state.module),
                  StartAtTail: state.module.__chronicle_reactor__(:start_at_tail),
                  Tags: [],
                  Filters: struct(ObserverFilters),
                  GenerationDelivery: encode_generation_delivery(state.generation_delivery)
                )
            )
        )
    )
  end

  defp hooks do
    %{
      kind: :reactor,
      build_result: &Dispatch.build_result/2,
      expired_result: &Dispatch.expired_result/2,
      notify: fn state, {:replay, signal, partition} ->
        notify_replay(state.module, signal, partition)
      end
    }
  end

  defp now_ms, do: System.monotonic_time(:millisecond)

  # Thin delegates kept on Handler (rather than inlined) so existing specs calling
  # Handler.handle_result/3 and Handler.side_effect_operation/2 directly keep working
  # unchanged after the dispatch logic moved to Cratis.Chronicle.Reactors.Dispatch.
  @doc false
  defdelegate handle_result(result, state, event_source_id), to: Dispatch

  @doc false
  defdelegate side_effect_operation(side_effect, event_source_id), to: Dispatch

  # EventGenerationDelivery enum: Compatibility = 0, Pinned = 1.
  defp encode_generation_delivery(:pinned), do: :Pinned
  defp encode_generation_delivery(_compatibility), do: :Compatibility

  @doc false
  defdelegate once_only_class?(module), to: Dispatch

  @doc false
  defdelegate replay_action(module, event_module, context), to: Dispatch

  @doc false
  defdelegate build_context(ctx, opts \\ []), to: Dispatch

  # Tears down the current observation stream and receiver task, returning a
  # clean state ready to (re)establish.
  # The receiver goes first: it may be waiting on a response process the close stops.
  defp teardown(state) do
    state = BatchRunner.reset(state)
    shutdown_task(state.receiver_task)
    ObservationStream.close(state.stream, state.response_processes)
    state = StreamReconnect.cancel(state)
    %{state | stream: nil, response_processes: [], receiver_task: nil}
  end

  defp shutdown_task(nil), do: :ok
  defp shutdown_task(%Task{} = task), do: Task.shutdown(task, :brutal_kill)
  defp shutdown_task(_), do: :ok

  # ReplayState enum: None = 0, BeginReplay = 1, EndReplay = 2,
  # BeginReplayPartition = 3, EndReplayPartition = 4.
  defp replay_state(events_to_observe) do
    case Map.get(events_to_observe, :ReplayState, :REPLAY_STATE_None) do
      none when none in [:REPLAY_STATE_None, 0] ->
        :none

      begin_replay when begin_replay in [:BeginReplay, 1] ->
        :begin_replay

      end_replay when end_replay in [:EndReplay, 2] ->
        :end_replay

      begin_partition when begin_partition in [:BeginReplayPartition, 3] ->
        :begin_replay_partition

      end_partition when end_partition in [:EndReplayPartition, 4] ->
        :end_replay_partition

      _ ->
        :none
    end
  end

  # Invokes the reactor module's optional replay-lifecycle callback (see
  # Cratis.Chronicle.Reactors.Reactor) for a replay-state transition. These are
  # notifications, not events dispatched through handle/2 — no ReactorResult
  # is sent back to Chronicle for them (mirroring the C# client), and a
  # raised exception is logged and swallowed rather than failing the stream.
  defp notify_replay(module, :begin_replay, _partition),
    do: safely_notify(module, :on_replay_begin, [])

  defp notify_replay(module, :end_replay, _partition),
    do: safely_notify(module, :on_replay_end, [])

  defp notify_replay(module, :begin_replay_partition, partition),
    do: safely_notify(module, :on_partition_replay_begin, [partition])

  defp notify_replay(module, :end_replay_partition, partition),
    do: safely_notify(module, :on_partition_replay_end, [partition])

  defp safely_notify(module, callback, args) do
    if function_exported?(module, callback, length(args)) do
      apply(module, callback, args)
    end
  rescue
    e -> Logger.warning("Reactor #{module} replay callback #{callback} raised: #{inspect(e)}")
  end
end
