# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.SessionResetPolicy do
  @moduledoc false

  # Decides when what the observers report about the session is a reason to start it over with a new connection id. A port of the .NET
  # client's `SessionResetPolicy`, over a clock that is passed in so every rule can be specified without waiting.
  #
  # Two things reach it. A stream that was refused, because the kernel will not let this connection id observe (`:refusal`), and a stream
  # the kernel answered `ClientIsNotConnected` (`:session_lost`), because it no longer knows the session.
  #
  #   * A refusal can still pass on the same id, so one is only counted. When they keep coming, with no gap longer than `maximum_refusal_gap`,
  #     for `refusal_threshold`, the refusal is lasting and the session is reset (unless `reset_on_lasting_refusal` is off).
  #   * A lost session is reset at once.
  #   * Resets are paced. The first is immediate; the next waits `initial_interval`, then twice that, up to `maximum_interval`, each
  #     at random in the upper half of its interval, so a kernel that keeps refusing a freshly reset session is not hammered with a reconnect
  #     storm. A connection that stayed healthy for `healthy_duration` starts the pacing over.
  #   * A report for a connection id that is no longer the live one is ignored: it says nothing about the session that replaced it.
  #
  # Every function takes `now` in milliseconds and returns the new policy. The functions that can ask for a reset return
  # `{:reset, reason}`, `{:wait, milliseconds}` (a reset is wanted but held back; ask `due/3` when the wait is over), `{:lasting_refusal, count}` (the refusal is lasting
  # and resetting is off) or `:none`.

  @defaults [
    reset_on_lasting_refusal: true,
    refusal_threshold: 120_000,
    initial_interval: 60_000,
    maximum_interval: 1_800_000,
    maximum_refusal_gap: 120_000
  ]

  @minimum_refusal_threshold 30_000
  @healthy_duration 600_000

  @type reason :: String.t()
  @type action ::
          {:reset, reason()}
          | {:wait, non_neg_integer()}
          | {:lasting_refusal, pos_integer()}
          | :none

  defstruct [
    :reset_on_lasting_refusal,
    :refusal_threshold,
    :initial_interval,
    :maximum_interval,
    :maximum_refusal_gap,
    :current_id,
    :id_started_at,
    :jitter_fun,
    last_report_at: nil,
    first_refusal_at: nil,
    last_refusal_at: nil,
    refusal_reports: 0,
    lasting_refusal_logged: false,
    reset_pending: false,
    scheduled_reason: nil,
    last_reset_at: nil,
    pacing_interval: 0,
    next_interval: nil
  ]

  @type t :: %__MODULE__{}

  @doc "The options, with their defaults."
  @spec defaults() :: keyword()
  def defaults, do: @defaults

  @doc "How long without a report on the live id clears the history of resets."
  @spec healthy_duration() :: pos_integer()
  def healthy_duration, do: @healthy_duration

  @doc """
  A policy for the session `current_id`, which began at `now`.

  Options: `:reset_on_lasting_refusal` (default `true`), `:refusal_threshold` (milliseconds, default two minutes, never under 30 seconds),
  `:initial_interval` (default a minute), `:maximum_interval` (default 30 minutes), `:maximum_refusal_gap` (default two minutes) and `:jitter_fun`
  (returns a float from 0 to 1; default `:rand.uniform/0`). Raises `ArgumentError` for an option out of range.
  """
  @spec new(keyword(), String.t() | nil, integer()) :: t()
  def new(opts, current_id, now) do
    opts = Keyword.merge(@defaults, Enum.reject(opts, fn {_key, value} -> is_nil(value) end))

    refusal_threshold = Keyword.fetch!(opts, :refusal_threshold)
    initial_interval = Keyword.fetch!(opts, :initial_interval)
    maximum_interval = Keyword.fetch!(opts, :maximum_interval)

    if not (is_integer(refusal_threshold) and refusal_threshold >= @minimum_refusal_threshold),
      do:
        raise(
          ArgumentError,
          "the refusal threshold must be at least #{@minimum_refusal_threshold} ms, got: #{inspect(refusal_threshold)}"
        )

    if not (is_integer(initial_interval) and initial_interval > 0),
      do:
        raise(
          ArgumentError,
          "the initial reset interval must be positive, got: #{inspect(initial_interval)}"
        )

    if not (is_integer(maximum_interval) and maximum_interval >= initial_interval),
      do:
        raise(
          ArgumentError,
          "the maximum reset interval must not be below the initial one, got: #{inspect(maximum_interval)}"
        )

    %__MODULE__{
      reset_on_lasting_refusal: Keyword.fetch!(opts, :reset_on_lasting_refusal),
      refusal_threshold: refusal_threshold,
      initial_interval: initial_interval,
      maximum_interval: maximum_interval,
      maximum_refusal_gap: Keyword.fetch!(opts, :maximum_refusal_gap),
      jitter_fun: Keyword.get(opts, :jitter_fun, &:rand.uniform/0),
      current_id: current_id,
      id_started_at: now,
      next_interval: initial_interval
    }
  end

  @doc """
  An observer's stream on `connection_id` was refused. Counted until the refusal is lasting; then a reset is asked for.
  """
  @spec report_refusal(t(), String.t() | nil, String.t() | nil, integer()) :: {action(), t()}
  def report_refusal(policy, connection_id, live_id, now) do
    with {:ok, policy} <- accept_report(policy, connection_id, live_id, now) do
      policy =
        if policy.refusal_reports == 0 or
             now - policy.last_refusal_at > policy.maximum_refusal_gap,
           do: %{policy | first_refusal_at: now, refusal_reports: 0},
           else: policy

      policy = %{policy | last_refusal_at: now, refusal_reports: policy.refusal_reports + 1}

      cond do
        now - policy.first_refusal_at < policy.refusal_threshold ->
          {:none, policy}

        policy.reset_on_lasting_refusal ->
          request_reset(
            %{policy | lasting_refusal_logged: true},
            "lasting connection refusal",
            now
          )

        # Lasting, and not to be reset for: the caller is told once, and the refusals go on being counted.
        not policy.lasting_refusal_logged ->
          {{:lasting_refusal, policy.refusal_reports}, %{policy | lasting_refusal_logged: true}}

        true ->
          {:none, policy}
      end
    end
  end

  @doc "The kernel no longer knows the session of `connection_id`: a reset is asked for."
  @spec report_session_lost(t(), String.t() | nil, String.t() | nil, integer()) :: {action(), t()}
  def report_session_lost(policy, connection_id, live_id, now) do
    with {:ok, policy} <- accept_report(policy, connection_id, live_id, now),
         do: request_reset(policy, "ClientIsNotConnected", now)
  end

  @doc """
  The session was dropped: the reset it may have been waiting for has happened, if the id moved on, and is owed no more otherwise.
  """
  @spec session_dropped(t(), String.t() | nil, String.t() | nil, integer()) :: t()
  def session_dropped(policy, dropped_id, live_id, now) do
    policy = observe_id(policy, live_id, now)

    if dropped_id == policy.current_id and is_nil(policy.scheduled_reason),
      do: %{policy | reset_pending: false},
      else: policy
  end

  @doc "Whether a reset that was held back is due: `{:reset, reason}` once it is, `{:wait, milliseconds}` before, `:none` when none is waiting."
  @spec due(t(), String.t() | nil, integer()) :: {action(), t()}
  def due(policy, live_id, now) do
    policy = observe_id(policy, live_id, now)

    case policy.scheduled_reason do
      nil ->
        {:none, policy}

      reason ->
        case time_until_reset(policy, now) do
          remaining when remaining > 0 -> {{:wait, remaining}, policy}
          _ -> signal(%{policy | scheduled_reason: nil}, reason, now)
        end
    end
  end

  @doc "A held-back reset that can no longer happen (the process is stopping): forget it, so a later report can ask again."
  @spec cancel_scheduled(t()) :: t()
  def cancel_scheduled(policy), do: %{policy | scheduled_reason: nil, reset_pending: false}

  # The live id changed: it is a new session, with a clean count of refusals and no reset owed.
  defp observe_id(%{current_id: id} = policy, id, _now), do: policy

  defp observe_id(policy, live_id, now) do
    %{
      policy
      | current_id: live_id,
        id_started_at: now,
        last_report_at: nil,
        refusal_reports: 0,
        lasting_refusal_logged: false,
        reset_pending: false,
        scheduled_reason: nil
    }
  end

  # `{:ok, policy}` for a report that counts, `{:none, policy}` for one that does not: for a session that is gone, or while a reset is
  # already on its way.
  defp accept_report(policy, connection_id, live_id, now) do
    policy = observe_id(policy, live_id, now)

    if connection_id != policy.current_id or policy.reset_pending do
      {:none, policy}
    else
      policy =
        if now - (policy.last_report_at || policy.id_started_at) >= @healthy_duration,
          do: %{policy | last_reset_at: nil, next_interval: policy.initial_interval},
          else: policy

      {:ok, %{policy | last_report_at: now}}
    end
  end

  defp request_reset(policy, reason, now) do
    policy = %{policy | reset_pending: true}
    remaining = time_until_reset(policy, now)

    if remaining <= 0 do
      signal(policy, reason, now)
    else
      {{:wait, remaining}, %{policy | scheduled_reason: reason}}
    end
  end

  defp time_until_reset(%{last_reset_at: nil}, _now), do: 0
  defp time_until_reset(policy, now), do: policy.pacing_interval - (now - policy.last_reset_at)

  defp signal(policy, reason, now) do
    jitter = 0.5 + 0.5 * min(max(policy.jitter_fun.(), 0.0), 1.0)
    interval = round(policy.next_interval * jitter)

    next =
      if policy.next_interval > div(policy.maximum_interval, 2),
        do: policy.maximum_interval,
        else: policy.next_interval * 2

    {{:reset, reason},
     %{policy | last_reset_at: now, pacing_interval: interval, next_interval: next}}
  end
end
