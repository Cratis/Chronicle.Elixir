# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.Session do
  @moduledoc false

  # Establishes and maintains a Chronicle client session via
  # ConnectionService.Connect. Chronicle requires a client to register its
  # ConnectionId before reactors or reducers can register observers.
  #
  # The server registers the client asynchronously in a Task.Run AFTER returning
  # the Connect stream, and only sends the first keepalive AFTER that registration
  # completes (plus ~1 second). So `ready?` is set to true on the first keepalive,
  # and observers (reactors/reducers) must wait until then before registering.
  #
  # Liveness is a two-way contract. `Cratis.Chronicle.Connections.KeepAlive` answers
  # every keepalive the kernel pushes, and the watchdog here treats a gap longer
  # than the keepalive timeout as a dead session. Both halves are needed: the kernel
  # does not close the Connect stream when its own watchdog evicts us, so waiting
  # for a stream error alone leaves a half-open session that looks connected
  # forever while observers receive nothing.
  #
  # A dropped session also condemns the channel it ran on. `Connection` sees a
  # transport die, but not every way a channel stops working: an expired auth
  # token fails every new RPC while the transport stays healthy, and a kernel
  # that evicted the session leaves the channel open — so retrying on the same
  # channel can loop forever. Every drop therefore asks
  # `Connection.reconnect/1` for a fresh channel, which also re-resolves
  # addresses and re-fetches authentication headers.

  use GenServer, restart: :permanent

  require Logger

  alias Cratis.Chronicle.Connections.{
    Connection,
    KeepAlive,
    Lifecycle,
    ResponseProcesses,
    SessionResetPolicy
  }

  alias Cratis.Chronicle.Observers.ReconnectBackoff

  alias Cratis.Chronicle.Contracts.Clients.{
    ConnectionService,
    ConnectRequest
  }

  # How long to wait before connecting again after the session dropped or a
  # connect failed. Mirrors the .NET client's ConnectionWatchdog: the wait starts
  # at a second and doubles while connecting keeps failing, up to thirty seconds.
  # Unlike .NET, every wait lands at random in the upper half of its ceiling, so
  # the clients a kernel restart dropped together do not come back together.
  #
  # The wait also keeps growing while sessions come up and drop again straight
  # away - the kernel answering ClientIsNotConnected right after registration,
  # say - and starts over only once a session stayed up for the longest wait.
  # Starting over on the first keepalive would not do: that loop sees one too.
  @reconnect_backoff [base_delay: 1_000, max_delay: 30_000, healthy_stream_duration: 30_000]

  # Mirrors the C# client: the kernel emits a keepalive every second and evicts
  # any client whose LastSeen falls more than 5 seconds behind
  # (connectedClients.staleThresholdSeconds). The client's own timeout is
  # configurable (the `:keepalive_timeout` client option) and belongs together
  # with that kernel setting.
  @keepalive_poll_interval 1_000
  @default_keepalive_timeout 5_000

  def start_link(opts) do
    case name_for(opts[:client_name]) do
      nil -> GenServer.start_link(__MODULE__, opts)
      name -> GenServer.start_link(__MODULE__, opts, name: name)
    end
  end

  @doc """
  Returns the connection ID for the session registered under `client_name`.
  """
  @spec connection_id(atom()) :: String.t()
  def connection_id(session_name) do
    GenServer.call(session_name, :connection_id)
  end

  @doc """
  Reports that the kernel no longer knows the session registered with
  `connection_id` - an observation stream was refused with `ClientIsNotConnected`,
  typically because the kernel restarted.

  Retrying a stream with the same connection id can never work, so the session is
  dropped and reconnected with a new connection id, which re-registers every
  reactor and reducer. A report for a connection id the session no longer uses is
  ignored, so a late report cannot drop the session that replaced it.
  """
  @spec session_lost(GenServer.server(), String.t() | nil) :: :ok
  def session_lost(session, connection_id) do
    GenServer.cast(session, {:session_lost, connection_id})
  end

  @doc """
  Reports that the kernel refused an observation stream of `connection_id`: it will not let that connection observe.

  A refusal can still pass, so one is only counted. Once they have kept coming for the refusal threshold (two minutes unless the
  `:session_reset` client option says otherwise) the session is reset with a new connection id, paced like every reset (see
  `Cratis.Chronicle.Connections.SessionResetPolicy`). A report for a connection id the session no longer uses is ignored.
  """
  @spec connection_refused(GenServer.server(), String.t() | nil) :: :ok
  def connection_refused(session, connection_id) do
    GenServer.cast(session, {:connection_refused, connection_id})
  end

  @doc false
  @spec name_for(atom() | nil) :: atom() | nil
  def name_for(nil), do: nil
  def name_for(client_name), do: :"#{client_name}.Session"

  @doc """
  Blocks until the session has received the first server keepalive, which means
  the server has finished calling OnClientConnected and the client is registered.
  Returns `:ok`.
  """
  @spec wait_until_ready(atom(), timeout()) :: :ok | {:error, :timeout}
  def wait_until_ready(session_name, timeout \\ 30_000) do
    deadline = System.monotonic_time(:millisecond) + timeout
    do_wait(session_name, deadline)
  end

  defp do_wait(session_name, deadline) do
    case GenServer.call(session_name, :ready?) do
      true ->
        :ok

      false ->
        remaining = deadline - System.monotonic_time(:millisecond)

        if remaining <= 0 do
          {:error, :timeout}
        else
          Process.sleep(min(200, remaining))
          do_wait(session_name, deadline)
        end
    end
  end

  @impl true
  def init(opts) do
    state = %{
      connection: Keyword.fetch!(opts, :connection),
      lifecycle: Keyword.get(opts, :lifecycle),
      connection_id: generate_connection_id(),
      keepalive_task: nil,
      response_processes: [],
      keepalive_fun: Keyword.get(opts, :keepalive_fun, &KeepAlive.answer/2),
      keepalive_timeout: Keyword.get(opts, :keepalive_timeout) || @default_keepalive_timeout,
      last_keepalive: nil,
      answers_failing_since: nil,
      watchdog_timer: nil,
      reconnect_timer: nil,
      skip_keep_alive: Keyword.get(opts, :skip_keep_alive, false),
      reconnect_backoff:
        ReconnectBackoff.new(@reconnect_backoff, Keyword.take(opts, [:jitter_fun, :now_fun])),
      send_after_fun: Keyword.get(opts, :send_after_fun, &Process.send_after(self(), &1, &2)),
      reset_policy: nil,
      reset_timer: nil,
      ready?: false
    }

    state = %{state | reset_policy: reset_policy(state, opts)}

    if Keyword.get(opts, :auto_connect, true), do: send(self(), :connect)
    {:ok, state}
  end

  @impl true
  def handle_call(:connection_id, _from, state) do
    {:reply, state.connection_id, state}
  end

  def handle_call(:ready?, _from, state) do
    {:reply, state.ready?, state}
  end

  @impl true
  def handle_cast({:session_lost, connection_id}, state) do
    if session_up?(state) and connection_id == state.connection_id do
      report(state, :report_session_lost, connection_id)
    else
      {:noreply, state}
    end
  end

  def handle_cast({:connection_refused, connection_id}, state) do
    if session_up?(state) and connection_id == state.connection_id do
      report(state, :report_refusal, connection_id)
    else
      {:noreply, state}
    end
  end

  @impl true
  # `skipKeepAlive`: no Connect stream and no watchdog - the session is "up" as soon as the
  # channel is. Suits short-lived processes; the kernel has no live connection to deliver
  # reactor and reducer events on.
  def handle_info(:connect, %{skip_keep_alive: true} = state) do
    state = %{state | reconnect_timer: nil}

    case Connection.session_channel(state.connection) do
      {:ok, _channel} ->
        state = %{state | connection_id: current_connection_id(state), ready?: true}
        notify_connected(state)
        {:noreply, state}

      {:error, _} ->
        {:noreply, schedule_reconnect(state)}
    end
  end

  def handle_info(:connect, state) do
    state = %{
      state
      | reconnect_timer: nil,
        reconnect_backoff: ReconnectBackoff.stream_opened(state.reconnect_backoff)
    }

    # The session runs on its own connection when the client dials one (see
    # Connection.session_channel/1), so observer traffic cannot starve keepalives.
    case Connection.session_channel(state.connection) do
      {:ok, channel} ->
        case start_session(channel, state) do
          {:ok, new_state} ->
            Logger.debug("Chronicle session established: #{new_state.connection_id}")
            {:noreply, new_state}

          {:error, reason} ->
            Logger.warning("Chronicle session failed to start: #{inspect(reason)}, retrying...")
            # The channel handed out was connected yet could not carry a
            # Connect call — suspect; retrying on it could fail identically
            # forever.
            Connection.reconnect(state.connection)
            {:noreply, schedule_reconnect(state)}
        end

      {:error, _} ->
        {:noreply, schedule_reconnect(state)}
    end
  end

  def handle_info(:keepalive_received, %{ready?: false} = state) do
    notify_connected(state)
    {:noreply, %{state | ready?: true, last_keepalive: now_ms()}}
  end

  def handle_info(:keepalive_received, state) do
    {:noreply, %{state | last_keepalive: now_ms()}}
  end

  # The kernel leaves the Connect stream open when its watchdog evicts a client,
  # so a silent stream — not an errored one — is the shape a half-disconnect
  # actually takes. Poll for the gap rather than waiting to be told.
  def handle_info(:watchdog, %{last_keepalive: nil} = state), do: {:noreply, state}

  def handle_info(:watchdog, state) do
    now = now_ms()

    cond do
      now - state.last_keepalive > state.keepalive_timeout ->
        {:noreply, drop_session(state, :keepalive_timeout)}

      # One answer that fails or stalls is forgiven: the next keepalive's answer keeps the kernel's LastSeen current. Answers that keep
      # failing for as long as the kernel waits before evicting the client mean the session is lost, whatever the stream says.
      state.answers_failing_since && now - state.answers_failing_since > state.keepalive_timeout ->
        {:noreply, drop_session(state, :keepalive_answers_failed)}

      true ->
        {:noreply, %{state | watchdog_timer: start_watchdog()}}
    end
  end

  # An answer outlives the session it was for by up to its timeout; what it says is about a session that is gone by then.
  def handle_info(:keepalive_answered, state) do
    if session_up?(state),
      do: {:noreply, %{state | answers_failing_since: nil}},
      else: {:noreply, state}
  end

  def handle_info({:keepalive_answer_failed, reason}, state) do
    if session_up?(state) do
      Logger.debug("Chronicle keepalive answer failed: #{inspect(reason)}")
      {:noreply, %{state | answers_failing_since: state.answers_failing_since || now_ms()}}
    else
      {:noreply, state}
    end
  end

  # A reset the policy held back, to pace the resets of a session the kernel keeps refusing, is due.
  def handle_info(:reset_due, state) do
    state = %{state | reset_timer: nil}
    {action, policy} = SessionResetPolicy.due(state.reset_policy, live_id(state), now_ms())
    act(%{state | reset_policy: policy}, action)
  end

  def handle_info({:session_down, reason}, state) do
    {:noreply, drop_session(state, reason)}
  end

  def handle_info(
        {:DOWN, _ref, :process, pid, reason},
        %{keepalive_task: %Task{pid: pid}} = state
      ) do
    {:noreply, drop_session(state, {:task_exited, reason})}
  end

  def handle_info(_msg, state), do: {:noreply, state}

  defp start_session(channel, state) do
    try do
      # The lifecycle owns the connection id and rotates it on every disconnect,
      # so read the current id at connect time to use a fresh one after a drop.
      connection_id = current_connection_id(state)

      request =
        struct(ConnectRequest,
          ConnectionId: connection_id,
          ClientVersion: "1.0.0",
          IsRunningWithDebugger: false,
          ProcessId: process_id(),
          # The BEAM has no reliable way to discover the OS executable path for
          # the running node (unlike a Debugger-attachable process on other
          # platforms), so this is reported empty rather than guessed — the
          # same gap and the same call, decided for the Elixir client.
          ProcessPath: "",
          MachineName: machine_name(),
          ClientType: "Elixir"
        )

      # The Connect stream is abandoned without being read to the end whenever the session
      # drops, so its response processes are recorded and stopped on teardown.
      snapshot = ResponseProcesses.snapshot()

      case ConnectionService.Stub.connect(channel, request) do
        {:ok, reply_stream} ->
          response_processes = ResponseProcesses.started_since(snapshot)
          handler = self()
          keepalive_fun = state.keepalive_fun

          task =
            Task.async(fn ->
              KeepAlive.run(handler, reply_stream, channel, connection_id, keepalive_fun)
            end)

          {:ok,
           %{
             state
             | keepalive_task: task,
               response_processes: response_processes,
               connection_id: connection_id,
               last_keepalive: now_ms(),
               watchdog_timer: start_watchdog()
           }}

        {:error, reason} ->
          {:error, reason}
      end
    rescue
      e -> {:error, e}
    end
  end

  defp reset_policy(state, opts) do
    SessionResetPolicy.new(
      Keyword.get(opts, :session_reset) || [],
      live_id(state),
      now_ms()
    )
  end

  # The id of the session the reports are about: the one this session connected with.
  defp live_id(state), do: state.connection_id

  defp report(state, report_fun, connection_id) do
    {action, policy} =
      apply(SessionResetPolicy, report_fun, [
        state.reset_policy,
        connection_id,
        live_id(state),
        now_ms()
      ])

    act(%{state | reset_policy: policy}, action)
  end

  defp act(state, :none), do: {:noreply, state}

  defp act(state, {:lasting_refusal, count}) do
    Logger.warning(
      "The kernel has refused this client's observers for a lasting time (#{count} refusals); " <>
        "not resetting the session, as its :session_reset option says"
    )

    {:noreply, state}
  end

  defp act(state, {:wait, delay}) do
    Logger.warning(
      "Chronicle session reset held back for #{delay} ms; the kernel keeps refusing it"
    )

    {:noreply, schedule_reset(state, delay)}
  end

  defp act(state, {:reset, reason}) do
    if session_up?(state) do
      Logger.warning("Resetting the Chronicle session: #{reason}")
      {:noreply, drop_session(state, :session_lost)}
    else
      {:noreply, state}
    end
  end

  defp schedule_reset(%{reset_timer: timer} = state, _delay) when not is_nil(timer), do: state

  defp schedule_reset(state, delay),
    do: %{state | reset_timer: state.send_after_fun.(:reset_due, delay)}

  # Tears the session down and schedules a fresh connect. Safe to call more than
  # once per drop: both the keepalive loop and the task monitor can report the
  # same failure, and only the first one gets to schedule a reconnect.
  defp drop_session(state, reason) do
    if session_up?(state) do
      Logger.warning("Chronicle session dropped: #{inspect(reason)}, reconnecting...")
      # Whatever killed the session makes the channel it ran on suspect, and
      # Connection cannot always observe the death itself (see the module
      # comment) — rebuild rather than retry on a possibly dead channel.
      Connection.reconnect(state.connection)
    end

    notify_disconnected(state, reason)

    policy =
      SessionResetPolicy.session_dropped(
        state.reset_policy,
        state.connection_id,
        live_id(state),
        now_ms()
      )

    %{state | reset_policy: policy}
    |> teardown()
    |> schedule_reconnect()
  end

  defp session_up?(state), do: not is_nil(state.keepalive_task || state.watchdog_timer)

  # The keepalive task goes first: it may be waiting on a response process being stopped.
  defp teardown(state) do
    shutdown_task(state.keepalive_task)
    ResponseProcesses.stop(state.response_processes)
    cancel_timer(state.watchdog_timer)

    %{
      state
      | keepalive_task: nil,
        response_processes: [],
        watchdog_timer: nil,
        last_keepalive: nil,
        answers_failing_since: nil,
        ready?: false
    }
  end

  defp current_connection_id(%{lifecycle: nil, connection_id: connection_id}), do: connection_id
  defp current_connection_id(%{lifecycle: lifecycle}), do: Lifecycle.connection_id(lifecycle)

  defp notify_connected(%{lifecycle: nil}), do: :ok

  defp notify_connected(%{lifecycle: lifecycle, connection_id: connection_id}) do
    Lifecycle.connected(lifecycle, connection_id)
  end

  # Only report a disconnect for a session that actually came up, so repeated
  # failed connect attempts don't spam observers with teardown notifications.
  # A lost session is always reported, even before its first keepalive: the
  # disconnect is what rotates the connection id the kernel refused.
  defp notify_disconnected(%{lifecycle: nil}, _reason), do: :ok

  defp notify_disconnected(%{lifecycle: lifecycle}, :session_lost),
    do: Lifecycle.disconnected(lifecycle)

  defp notify_disconnected(%{ready?: false}, _reason), do: :ok

  defp notify_disconnected(%{lifecycle: lifecycle}, _reason),
    do: Lifecycle.disconnected(lifecycle)

  defp start_watchdog do
    Process.send_after(self(), :watchdog, @keepalive_poll_interval)
  end

  defp schedule_reconnect(%{reconnect_timer: timer} = state) when not is_nil(timer), do: state

  defp schedule_reconnect(state) do
    {delay, backoff} = ReconnectBackoff.next_delay(state.reconnect_backoff)
    %{state | reconnect_timer: state.send_after_fun.(:connect, delay), reconnect_backoff: backoff}
  end

  defp shutdown_task(nil), do: :ok
  defp shutdown_task(%Task{} = task), do: Task.shutdown(task, :brutal_kill)
  defp shutdown_task(_), do: :ok

  defp cancel_timer(nil), do: :ok
  defp cancel_timer(timer), do: Process.cancel_timer(timer)

  defp now_ms, do: System.monotonic_time(:millisecond)

  defp generate_connection_id do
    :crypto.strong_rand_bytes(8) |> Base.encode16(case: :lower)
  end

  defp process_id do
    :os.getpid() |> List.to_integer()
  end

  defp machine_name do
    case :inet.gethostname() do
      {:ok, hostname} -> List.to_string(hostname)
      {:error, _reason} -> ""
    end
  end
end
