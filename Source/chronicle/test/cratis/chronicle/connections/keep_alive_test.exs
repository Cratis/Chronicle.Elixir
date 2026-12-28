# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.KeepAliveTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Cratis.Chronicle.Connections.KeepAlive

  defp answering(test_pid, result \\ :ok) do
    fn channel, connection_id ->
      send(test_pid, {:answered, channel, connection_id})
      result
    end
  end

  # The kernel pushes a keepalive a second apart; an answer that is still out when the next one arrives is not answered again.
  # Pacing the stream gives each answer time to finish, so a spec counts answers deterministically.
  defp paced(items, gap \\ 40), do: Stream.each(items, fn _ -> Process.sleep(gap) end)

  test "answers every keepalive the kernel pushes" do
    stream = paced([{:ok, :keepalive}, {:ok, :keepalive}, {:ok, :keepalive}])

    KeepAlive.run(self(), stream, :channel, "conn-1", answering(self()))

    # Without one answer per keepalive the kernel's LastSeen goes stale and the
    # client is evicted while the stream stays open — the reported bug.
    assert_receive {:answered, :channel, "conn-1"}
    assert_receive {:answered, :channel, "conn-1"}
    assert_receive {:answered, :channel, "conn-1"}
  end

  test "reports liveness to the handler for every keepalive" do
    stream = [{:ok, :keepalive}, {:ok, :keepalive}]

    KeepAlive.run(self(), stream, :channel, "conn-1", answering(self()))

    assert_receive :keepalive_received
    assert_receive :keepalive_received
  end

  test "reports the session as down when the stream errors" do
    stream = [{:ok, :keepalive}, {:error, :unavailable}]

    KeepAlive.run(self(), stream, :channel, "conn-1", answering(self()))

    assert_receive {:session_down, :unavailable}
  end

  test "reports the session as down when the stream ends" do
    KeepAlive.run(self(), [{:ok, :keepalive}], :channel, "conn-1", answering(self()))

    assert_receive {:session_down, :stream_ended}
  end

  describe "an answer" do
    test "is reported once it succeeded" do
      KeepAlive.run(self(), [{:ok, :keepalive}], :channel, "conn-1", answering(self()))

      assert_receive :keepalive_answered
    end

    test "that fails is reported, and does not end the session or stop the answers behind it" do
      stream = paced([{:ok, :keepalive}, {:ok, :keepalive}, {:ok, :keepalive}])

      KeepAlive.run(self(), stream, :channel, "conn-1", answering(self(), {:error, :boom}))

      # One failed answer is not a lost session: the next keepalive's answer can still reach the kernel in time. How long they may
      # keep failing is for the session to say.
      assert_receive {:keepalive_answer_failed, :boom}
      assert_receive {:answered, :channel, "conn-1"}
      assert_receive {:answered, :channel, "conn-1"}
      assert_receive {:answered, :channel, "conn-1"}
      assert_receive {:session_down, :stream_ended}
    end

    test "that raises is reported as a failure" do
      raising = fn _channel, _connection_id -> raise "boom" end

      KeepAlive.run(self(), [{:ok, :keepalive}], :channel, "conn-1", raising)

      assert_receive {:keepalive_answer_failed,
                      {:exit, {%RuntimeError{message: "boom"}, _stacktrace}}}
    end

    test "that stalls does not hold up the keepalives behind it" do
      test = self()

      stalling = fn _channel, _connection_id ->
        send(test, :answer_started)
        Process.sleep(5_000)
        :ok
      end

      stream = paced([{:ok, :keepalive}, {:ok, :keepalive}, {:ok, :keepalive}])
      KeepAlive.run(self(), stream, :channel, "conn-1", stalling, answer_timeout: 5_000)

      # The loop read the whole stream, and told the handler of every keepalive, while the first answer was still out.
      assert_received :answer_started
      assert_received :keepalive_received
      assert_received :keepalive_received
      assert_received :keepalive_received
      assert_received {:session_down, :stream_ended}
    end

    test "is not repeated for a keepalive that arrives while it is still out" do
      test = self()

      slow = fn _channel, _connection_id ->
        send(test, :answered)
        Process.sleep(300)
        :ok
      end

      stream = paced([{:ok, :keepalive}, {:ok, :keepalive}, {:ok, :keepalive}])
      KeepAlive.run(self(), stream, :channel, "conn-1", slow, answer_timeout: 5_000)

      assert_received :answered
      refute_received :answered
    end

    test "is given up on at the timeout, and the next keepalive is answered" do
      test = self()
      calls = :counters.new(1, [])

      first_stalls = fn _channel, _connection_id ->
        :counters.add(calls, 1, 1)
        call = :counters.get(calls, 1)
        send(test, {:answered, call})
        if call == 1, do: Process.sleep(5_000), else: :ok
      end

      stream = paced([{:ok, :keepalive}, {:ok, :keepalive}, {:ok, :keepalive}], 120)
      KeepAlive.run(self(), stream, :channel, "conn-1", first_stalls, answer_timeout: 60)

      assert_received {:answered, 1}
      assert_received {:keepalive_answer_failed, :timeout}
      assert_received {:answered, 2}
      assert_received :keepalive_answered
    end
  end

  describe "the status the kernel reports" do
    # The captured log is shared with every test that runs at the same time, so look
    # only for what a status can say, never for an empty log.
    @status_line ~r/Chronicle (reports|is accepting)/

    defp run_with(statuses) do
      stream = statuses |> Enum.map(&{:ok, %{Status: &1}}) |> paced()

      capture_log([level: :info], fn ->
        KeepAlive.run(self(), stream, :channel, "c", answering(self()))
      end)
    end

    test "is quiet while the kernel is accepting" do
      refute run_with([:Accepting, :Accepting]) =~ @status_line
    end

    test "reads a keepalive without a status as accepting" do
      log =
        capture_log([level: :info], fn ->
          KeepAlive.run(self(), [{:ok, %{}}, {:ok, :keepalive}], :channel, "c", answering(self()))
        end)

      refute log =~ @status_line
    end

    test "warns once when the kernel becomes busy, however many keepalives say so" do
      log = run_with([:Accepting, :Degraded, :Degraded, :Degraded])

      assert length(String.split(log, "reports that it is busy")) == 2
    end

    test "warns when the kernel is recovering" do
      assert run_with([:Recovering]) =~ "recovering"
    end

    test "says when the kernel accepts calls normally again" do
      log = run_with([:Degraded, :Accepting])

      assert log =~ "reports that it is busy"
      assert log =~ "accepting calls normally again"
    end

    test "does not crash on a status it does not know" do
      assert run_with([99]) =~ "status this client does not know"
    end

    test "still answers every keepalive" do
      run_with([:Degraded, :Recovering])

      assert_receive {:answered, :channel, "c"}
      assert_receive {:answered, :channel, "c"}
    end
  end
end
