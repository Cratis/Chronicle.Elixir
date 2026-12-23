# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ReadModels.Resilience do
  @moduledoc false

  alias Cratis.Chronicle.Connections.Lifecycle

  alias Cratis.Chronicle.Contracts.ReadModels.{
    GetAllInstancesRequest,
    GetInstanceByKeyRequest,
    GetInstancesRequest,
    ReadModels
  }

  @registered_wait_timeout 30_000
  @default_attempts 24
  @default_delay 250
  # These RPCs do not specify a timeout. grpc 1.1 gives unary RPCs 10 seconds.
  @unary_timeout 10_000
  @unavailable_attempts 5
  @wait_budget 10_000
  @initial_backoff 1_000

  @doc """
  Runs `fun`, retrying the transient "reducer is not connected" error.

  Waits for `lifecycle` (when given) to reach the `:registered` phase before the
  first attempt. `fun` must return `{:ok, term()}` or `{:error, term()}`; any
  other result is returned as-is without retrying.

  ## Options

    * `:attempts` — maximum number of attempts (default `#{@default_attempts}`).
    * `:delay` — delay between attempts in milliseconds (default `#{@default_delay}`).
    * `:wait_timeout` — how long to wait for `:registered` (default `#{@registered_wait_timeout}`).
  """
  @spec call(GenServer.server() | nil, (-> {:ok, term()} | {:error, term()}), keyword()) ::
          {:ok, term()} | {:error, term()} | term()
  def call(lifecycle, fun, opts \\ []) when is_function(fun, 0) do
    wait_until_registered(lifecycle, Keyword.get(opts, :wait_timeout, @registered_wait_timeout))

    attempt(fn _ -> fun.() end, %{
      attempt: 1,
      settle_limit: Keyword.get(opts, :attempts, @default_attempts),
      settle_delay: Keyword.get(opts, :delay, @default_delay),
      wait: &Process.sleep/1,
      waited: 0,
      retry_unavailable?: false
    })
  end

  @doc false
  @spec read(map(), %GRPC.Channel{}, {atom(), struct()}, keyword()) ::
          {:ok, term()} | {:error, term()}
  def read(config, channel, {rpc, request} = read, timing \\ []) do
    lifecycle = Map.get(config, :lifecycle)
    fun = fn opts -> apply(ReadModels.Stub, rpc, [channel, request, opts]) end

    if retryable_read?(read) do
      wait_until_registered(lifecycle, @registered_wait_timeout)
      now = Keyword.get(timing, :now, fn -> System.monotonic_time(:millisecond) end)
      connection = GenServer.whereis(config.connection)

      attempt(fun, %{
        attempt: 1,
        settle_limit: @default_attempts,
        settle_delay: @default_delay,
        wait: Keyword.get(timing, :wait, &Process.sleep/1),
        waited: 0,
        now: now,
        deadline: now.() + @unary_timeout,
        # Retries on Unavailable share the deadline of the attempt that first got it.
        # A retry while the reducer connects is a new call with a full timeout.
        retry_unavailable?: true,
        alive?: fn -> channel_alive?(connection, channel) end,
        backoff: @initial_backoff
      })
    else
      call(lifecycle, fn -> fun.([]) end)
    end
  end

  @doc """
  Returns `true` when `error` is the transient reducer-not-connected error the
  kernel returns during the post-connect settle window.
  """
  @spec reducer_not_connected?(term()) :: boolean()
  def reducer_not_connected?(%GRPC.RPCError{status: 2, message: message}) when is_binary(message),
    do: String.contains?(message, "is not connected")

  def reducer_not_connected?(_), do: false

  # A non-empty SessionId can open a server-side projection, so do not retry Unavailable.
  defp retryable_read?({:get_instance_by_key, %GetInstanceByKeyRequest{SessionId: ""}}), do: true
  defp retryable_read?({:get_all_instances, %GetAllInstancesRequest{}}), do: true
  defp retryable_read?({:get_instances, %GetInstancesRequest{}}), do: true
  defp retryable_read?(_), do: false

  defp attempt(fun, state, opts \\ []) do
    case fun.(opts) do
      {:error, %GRPC.RPCError{status: 14}} = result when state.retry_unavailable? ->
        retry_unavailable(fun, state, result)

      {:error, error} = result ->
        if state.attempt < state.settle_limit and reducer_not_connected?(error) do
          state.wait.(state.settle_delay)
          attempt(fun, state |> advance(state.settle_delay) |> renew_deadline())
        else
          result
        end

      result ->
        result
    end
  end

  defp retry_unavailable(fun, state, result) do
    remaining_wait = @wait_budget - state.waited

    if state.attempt < @unavailable_attempts and state.backoff <= remaining_wait do
      # grpc 1.1 only exposes trailers on success, even with return_headers: true.
      # The error has no retry-after metadata, so always use the jittered backoff.
      delay = min(jitter(state.backoff), remaining_wait)

      state = %{state | backoff: min(div(state.backoff * 3, 2), @wait_budget), settle_limit: 0}
      wait_and_retry(fun, state, delay, result)
    else
      result
    end
  end

  defp wait_and_retry(fun, %{deadline: deadline} = state, delay, result) do
    if state.alive?.() and delay < deadline - state.now.() do
      # Wait in the caller, with no timer message or retry worker to outlive it.
      state.wait.(delay)

      remaining_time = deadline - state.now.()

      if remaining_time > 0 and state.alive?.() do
        attempt(fun, advance(state, delay), timeout: remaining_time)
      else
        result
      end
    else
      result
    end
  end

  defp advance(state, delay),
    do: %{state | attempt: state.attempt + 1, waited: state.waited + delay}

  defp renew_deadline(%{deadline: _} = state),
    do: %{state | deadline: state.now.() + @unary_timeout}

  defp renew_deadline(state), do: state

  defp jitter(backoff) do
    range = div(backoff, 5)
    backoff + :rand.uniform(2 * range + 1) - range - 1
  end

  defp channel_alive?(connection, channel) do
    is_pid(connection) and Process.alive?(connection) and transport_alive?(channel)
  end

  defp transport_alive?(%GRPC.Channel{adapter_payload: %{conn_pid: pid}}) when is_pid(pid),
    do: Process.alive?(pid)

  defp transport_alive?(%GRPC.Channel{ref: ref, adapter_payload: nil}),
    do: match?({:ok, _}, GRPC.Client.Connection.get_channel(ref))

  defp transport_alive?(_channel), do: true

  defp wait_until_registered(nil, _timeout), do: :ok

  defp wait_until_registered(lifecycle, timeout) do
    Lifecycle.wait_until(lifecycle, :registered, timeout)
  rescue
    _ -> :ok
  catch
    :exit, _ -> :ok
  end
end
