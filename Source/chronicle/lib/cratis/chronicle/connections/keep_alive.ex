# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.KeepAlive do
  @moduledoc false

  # Drives the client half of Chronicle's keepalive ping-pong.
  #
  # The kernel pushes a ConnectionKeepAlive down the Connect server stream once
  # per second. For each one the client must call back the *separate* unary
  # ConnectionKeepAlive RPC, which bumps LastSeen on the kernel's
  # ConnectedClients grain. A client that only consumes the stream without ever
  # answering is evicted once LastSeen falls more than 5 seconds behind, and the
  # kernel then unsubscribes its observers — so reactors and reducers go silent
  # roughly a minute after startup while the Connect stream itself stays open
  # and every append keeps working. This mirrors the C# client's
  # ChronicleConnection.HandleConnection.

  require Logger

  alias Cratis.Chronicle.Contracts.Clients.ConnectionService
  alias Cratis.Chronicle.Contracts.Clients.ConnectionKeepAlive, as: KeepAliveMessage

  @typedoc "Answers a single keepalive. Replaceable in tests."
  @type answer_fun :: (%GRPC.Channel{}, String.t() -> :ok | {:error, term()})

  # The kernel evicts a client whose answers stop for more than five seconds, and sends the next keepalive a second after the last. An answer
  # that has not come back in three is given up on, so the next keepalive's answer can still keep the session alive; the .NET client does
  # the same (`KeepAliveAnswerTimeout`).
  @answer_timeout 3_000

  @doc """
  Consumes the Connect reply stream, answering every keepalive and reporting
  liveness back to `handler`.

  Sends `:keepalive_received` to `handler` for each keepalive, and exactly one
  `{:session_down, reason}` once the stream errors or ends.

  An answer is made off the loop that reads the stream, so one that stalls does not hold up the keepalives behind it, and a
  keepalive that arrives while an answer is still out is not answered again: that answer is what keeps the kernel's `LastSeen`
  current. The handler hears of each answer's outcome, `:keepalive_answered` or `{:keepalive_answer_failed, reason}`, and decides
  how long answers may keep failing before the session counts as lost.
  """
  @spec run(pid(), Enumerable.t(), %GRPC.Channel{}, String.t(), answer_fun(), keyword()) :: :ok
  def run(
        handler,
        reply_stream,
        channel,
        connection_id,
        answer_fun \\ &__MODULE__.answer/2,
        opts \\ []
      ) do
    answer_timeout = Keyword.get(opts, :answer_timeout, @answer_timeout)

    {reason, _status, _pending} =
      Enum.reduce_while(reply_stream, {:stream_ended, :accepting, nil}, fn
        {:ok, keepalive}, {_reason, status, pending} ->
          send(handler, :keepalive_received)
          status = observe_status(status, keepalive)

          pending =
            answer(pending, handler, answer_fun, channel, connection_id, answer_timeout)

          {:cont, {:stream_ended, status, pending}}

        {:error, reason}, {_reason, status, pending} ->
          {:halt, {reason, status, pending}}
      end)

    send(handler, {:session_down, reason})
    :ok
  end

  defp answer(pending, handler, answer_fun, channel, connection_id, timeout) do
    if is_pid(pending) and Process.alive?(pending) do
      pending
    else
      spawn(fn ->
        # An answer that crashes is a failed answer to report, not the end of this process before it can.
        Process.flag(:trap_exit, true)
        task = Task.async(fn -> answer_fun.(channel, connection_id) end)

        outcome =
          case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
            {:ok, :ok} -> :keepalive_answered
            {:ok, {:error, reason}} -> {:keepalive_answer_failed, reason}
            {:exit, reason} -> {:keepalive_answer_failed, {:exit, reason}}
            nil -> {:keepalive_answer_failed, :timeout}
          end

        send(handler, outcome)
      end)
    end
  end

  # The kernel says in each keepalive whether it is taking on work: `Accepting`, `Degraded` (busy)
  # or `Recovering`. A kernel that says nothing is accepting. The client logs when that changes and
  # otherwise carries on as before; its calls are retried by their own backoff.
  defp observe_status(previous, keepalive) do
    current = kernel_status(if is_map(keepalive), do: Map.get(keepalive, :Status))

    if current != previous do
      log_status_change(previous, current)
    end

    current
  end

  defp kernel_status(status) when status in [nil, :Accepting, 0], do: :accepting
  defp kernel_status(status) when status in [:Degraded, 1], do: :degraded
  defp kernel_status(status) when status in [:Recovering, 2], do: :recovering
  defp kernel_status(_unknown), do: :unknown

  defp log_status_change(_previous, :accepting),
    do: Logger.info("Chronicle is accepting calls normally again")

  defp log_status_change(_previous, :degraded),
    do:
      Logger.warning("Chronicle reports that it is busy; calls may be slow or be asked to retry")

  defp log_status_change(_previous, :recovering),
    do:
      Logger.warning(
        "Chronicle reports that it is recovering; calls may be slow or be asked to retry"
      )

  defp log_status_change(_previous, :unknown),
    do: Logger.warning("Chronicle reports a status this client does not know")

  @doc """
  Answers a single keepalive by calling the unary ConnectionKeepAlive RPC.
  """
  @spec answer(%GRPC.Channel{}, String.t()) :: :ok | {:error, term()}
  def answer(channel, connection_id) do
    case ConnectionService.Stub.connection_keep_alive(
           channel,
           struct(KeepAliveMessage, ConnectionId: connection_id),
           timeout: @answer_timeout
         ) do
      {:ok, _empty} -> :ok
      {:error, reason} -> {:error, reason}
    end
  rescue
    e -> {:error, e}
  end
end
