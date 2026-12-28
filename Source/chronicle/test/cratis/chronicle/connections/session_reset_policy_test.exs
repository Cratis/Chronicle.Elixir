# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.SessionResetPolicyTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Connections.SessionResetPolicy, as: Policy

  @second 1_000
  @minute 60_000

  # Defaults: a refusal is lasting after two minutes, the first reset is immediate, then a minute, two, four... up to half an hour.
  defp policy(opts \\ [], id \\ "id-1", now \\ 0),
    do: Policy.new([jitter_fun: fn -> 1.0 end] ++ opts, id, now)

  describe "creating one" do
    test "has the documented defaults" do
      policy = Policy.new([], "id", 0)

      assert policy.reset_on_lasting_refusal
      assert policy.refusal_threshold == 2 * @minute
      assert policy.initial_interval == @minute
      assert policy.maximum_interval == 30 * @minute
    end

    test "refuses a refusal threshold under half a minute" do
      assert_raise ArgumentError, ~r/refusal threshold/, fn ->
        policy(refusal_threshold: 29_999)
      end

      assert %Policy{} = policy(refusal_threshold: 30_000)
    end

    test "refuses an initial interval that is not positive" do
      assert_raise ArgumentError, ~r/initial reset interval/, fn ->
        policy(initial_interval: 0)
      end
    end

    test "refuses a maximum interval below the initial one" do
      assert_raise ArgumentError, ~r/maximum reset interval/, fn ->
        policy(initial_interval: 10_000, maximum_interval: 9_999)
      end
    end
  end

  describe "a refusal" do
    test "is only counted before it has lasted the threshold" do
      {action, policy} = Policy.report_refusal(policy(), "id-1", "id-1", 0)
      assert action == :none

      {action, _policy} = Policy.report_refusal(policy, "id-1", "id-1", 119_999)
      assert action == :none
    end

    test "resets the session once it has lasted the threshold" do
      {:none, policy} = Policy.report_refusal(policy(), "id-1", "id-1", 0)
      {:none, policy} = Policy.report_refusal(policy, "id-1", "id-1", @minute)

      assert {{:reset, "lasting connection refusal"}, _policy} =
               Policy.report_refusal(policy, "id-1", "id-1", 2 * @minute)
    end

    test "restarts the count when the gap between refusals is longer than allowed" do
      {:none, policy} =
        Policy.report_refusal(policy(maximum_refusal_gap: @minute), "id-1", "id-1", 0)

      # A pause of more than a minute: the refusals before it say the connection recovered in between.
      {:none, policy} = Policy.report_refusal(policy, "id-1", "id-1", @minute + 1)

      assert {:none, _policy} = Policy.report_refusal(policy, "id-1", "id-1", 2 * @minute + 1)
      assert {:none, _policy} = Policy.report_refusal(policy, "id-1", "id-1", 2 * @minute + 2)
    end

    test "keeps counting while the refusals stay within the gap" do
      policy =
        Enum.reduce(0..9, policy(maximum_refusal_gap: @minute), fn step, policy ->
          {:none, policy} = Policy.report_refusal(policy, "id-1", "id-1", step * 10 * @second)
          policy
        end)

      assert {{:reset, _}, _policy} = Policy.report_refusal(policy, "id-1", "id-1", 2 * @minute)
    end

    test "is told once, and then counted, when resetting is off" do
      policy = policy(reset_on_lasting_refusal: false)
      {:none, policy} = Policy.report_refusal(policy, "id-1", "id-1", 0)

      {action, policy} = Policy.report_refusal(policy, "id-1", "id-1", 2 * @minute)
      assert action == {:lasting_refusal, 2}

      assert {:none, _policy} = Policy.report_refusal(policy, "id-1", "id-1", 3 * @minute)
    end

    test "that stops before the threshold asks for nothing, however late the next one is" do
      {:none, policy} = Policy.report_refusal(policy(), "id-1", "id-1", 0)
      {:none, policy} = Policy.report_refusal(policy, "id-1", "id-1", 30 * @second)

      assert {:none, policy} = Policy.due(policy, "id-1", 10 * @minute)
      assert policy.scheduled_reason == nil
    end

    test "for an earlier connection says nothing about the live one" do
      {:none, policy} = Policy.report_refusal(policy(), "id-1", "id-2", 0)
      {:none, policy} = Policy.report_refusal(policy, "id-1", "id-2", 10 * @minute)

      assert policy.refusal_reports == 0
    end

    test "starts a new count for a new connection id" do
      {:none, policy} = Policy.report_refusal(policy(), "id-1", "id-1", 0)
      {:none, policy} = Policy.report_refusal(policy, "id-1", "id-1", @minute)

      # The id moved on: what id-1 was refused says nothing about id-2.
      {:none, policy} = Policy.report_refusal(policy, "id-2", "id-2", 2 * @minute)
      assert policy.refusal_reports == 1
    end
  end

  describe "a lost session" do
    test "is reset at once the first time" do
      assert {{:reset, "ClientIsNotConnected"}, _policy} =
               Policy.report_session_lost(policy(), "id-1", "id-1", 0)
    end

    test "is not reset for a connection that is no longer the live one" do
      assert {:none, _policy} = Policy.report_session_lost(policy(), "id-1", "id-2", 0)
    end

    test "is reset once, however many observers report it at the same time" do
      {{:reset, _}, policy} = Policy.report_session_lost(policy(), "id-1", "id-1", 0)

      assert {:none, policy} = Policy.report_session_lost(policy, "id-1", "id-1", 1)
      assert {:none, _policy} = Policy.report_session_lost(policy, "id-1", "id-1", 2)
    end

    test "soon after a reset is held back until the interval has passed" do
      {{:reset, _}, policy} = Policy.report_session_lost(policy(), "id-1", "id-1", 0)
      policy = Policy.session_dropped(policy, "id-1", "id-2", 100)

      # The new session is refused again 10 seconds in: a reset waits out the minute, at the top of the jitter.
      assert {{:wait, 50_000}, policy} =
               Policy.report_session_lost(policy, "id-2", "id-2", 10 * @second)

      assert {{:wait, 10_000}, policy} = Policy.due(policy, "id-2", 50 * @second)
      assert {{:reset, "ClientIsNotConnected"}, _policy} = Policy.due(policy, "id-2", @minute)
    end

    test "waits at least half the interval with the lowest jitter, the whole of it with the highest" do
      lowest = Policy.new([jitter_fun: fn -> 0.0 end], "id-1", 0)
      {{:reset, _}, lowest} = Policy.report_session_lost(lowest, "id-1", "id-1", 0)
      lowest = Policy.session_dropped(lowest, "id-1", "id-2", 0)
      assert {{:wait, 30_000}, _} = Policy.report_session_lost(lowest, "id-2", "id-2", 0)

      highest = Policy.new([jitter_fun: fn -> 1.0 end], "id-1", 0)
      {{:reset, _}, highest} = Policy.report_session_lost(highest, "id-1", "id-1", 0)
      highest = Policy.session_dropped(highest, "id-1", "id-2", 0)
      assert {{:wait, 60_000}, _} = Policy.report_session_lost(highest, "id-2", "id-2", 0)
    end

    test "doubles the interval with each reset, up to the maximum" do
      policy = policy(initial_interval: @minute, maximum_interval: 3 * @minute)

      {{:reset, _}, policy} = Policy.report_session_lost(policy, "id-1", "id-1", 0)
      assert policy.next_interval == 2 * @minute
      policy = Policy.session_dropped(policy, "id-1", "id-2", 0)

      {{:wait, 60_000}, policy} = Policy.report_session_lost(policy, "id-2", "id-2", 0)
      {{:reset, _}, policy} = Policy.due(policy, "id-2", @minute)
      assert policy.next_interval == 3 * @minute
      assert policy.pacing_interval == 2 * @minute
      policy = Policy.session_dropped(policy, "id-2", "id-3", @minute)

      {{:wait, 120_000}, policy} = Policy.report_session_lost(policy, "id-3", "id-3", @minute)
      {{:reset, _}, policy} = Policy.due(policy, "id-3", 3 * @minute)
      assert policy.next_interval == 3 * @minute
    end

    test "after a quiet period starts the pacing over" do
      {{:reset, _}, policy} = Policy.report_session_lost(policy(), "id-1", "id-1", 0)
      policy = Policy.session_dropped(policy, "id-1", "id-2", 0)

      # Ten minutes without a report on the live id: the connection was healthy, so the next reset is immediate again.
      healthy = Policy.healthy_duration()
      assert {{:reset, _}, policy} = Policy.report_session_lost(policy, "id-2", "id-2", healthy)
      assert policy.next_interval == 2 * @minute
    end

    test "is not held back for a refusal that was long ago" do
      {:none, policy} = Policy.report_refusal(policy(), "id-1", "id-1", 0)

      {{:reset, "ClientIsNotConnected"}, _policy} =
        Policy.report_session_lost(policy, "id-1", "id-1", 30 * @second)
    end

    test "that was held back is forgotten when the connection id moves on before it is due" do
      {{:reset, _}, policy} = Policy.report_session_lost(policy(), "id-1", "id-1", 0)
      policy = Policy.session_dropped(policy, "id-1", "id-2", 0)
      {{:wait, _}, policy} = Policy.report_session_lost(policy, "id-2", "id-2", 1_000)

      assert {:none, policy} = Policy.due(policy, "id-3", 2_000)
      assert policy.scheduled_reason == nil
      assert policy.reset_pending == false
    end

    test "can be asked for again when a held-back reset was cancelled" do
      {{:reset, _}, policy} = Policy.report_session_lost(policy(), "id-1", "id-1", 0)
      policy = Policy.session_dropped(policy, "id-1", "id-2", 0)
      {{:wait, _}, policy} = Policy.report_session_lost(policy, "id-2", "id-2", 1_000)

      policy = Policy.cancel_scheduled(policy)

      assert {{:wait, _}, _policy} = Policy.report_session_lost(policy, "id-2", "id-2", 2_000)
    end
  end

  describe "a session dropped" do
    test "without its id being rotated owes no reset that was already consumed" do
      {{:reset, _}, policy} = Policy.report_session_lost(policy(), "id-1", "id-1", 0)

      # The drop happened, but the handshake never completed: the id is still id-1 and a new report is a new request.
      policy = Policy.session_dropped(policy, "id-1", "id-1", 10)

      assert {{:wait, _}, _policy} = Policy.report_session_lost(policy, "id-1", "id-1", 20)
    end
  end
end
