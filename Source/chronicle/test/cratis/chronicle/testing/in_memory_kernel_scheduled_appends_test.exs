# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.InMemoryKernelScheduledAppendsTest do
  use ExUnit.Case, async: true

  import Cratis.Chronicle.Testing.Assertions

  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.EventSequences.ScheduledAppend
  alias Cratis.Chronicle.EventSequences.ScheduledAppends.{CancelResult, ScheduleResult}
  alias Cratis.Chronicle.Testing

  defmodule TrialEnded do
    use Cratis.Chronicle.Events.EventType, id: "testing-trial-ended"

    schema do
      field :ends_at, :string, default: nil
    end
  end

  defmodule TrialEndNoted do
    use Cratis.Chronicle.Events.EventType, id: "testing-trial-end-noted"

    schema do
    end
  end

  defmodule UniqueTrial do
    use Cratis.Chronicle.Events.EventType, id: "testing-unique-trial"

    unique_event_type(name: "TestingOneTrial")

    schema do
    end
  end

  defmodule NotRegistered do
    use Cratis.Chronicle.Events.EventType, id: "testing-not-registered"

    schema do
    end
  end

  defmodule Noter do
    use Cratis.Chronicle.Reactors.Reactor

    @impl true
    def handle(%TrialEnded{}, _context), do: {:ok, %TrialEndNoted{}}
  end

  setup do
    {:ok, client} =
      Testing.start_supervised_client(
        event_types: [TrialEnded, TrialEndNoted, UniqueTrial],
        reactors: [Noter]
      )

    on_exit(fn -> Testing.stop_supervised_client(client) end)
    start = ~U[2026-12-01 10:00:00Z]
    :ok = Testing.set_time(client, start)
    %{client: client, start: start, due: DateTime.add(start, 14 * 86_400, :second)}
  end

  test "appends nothing until the clock reaches the due time, then appends the event", %{
    client: client,
    due: due
  } do
    assert {:ok, %ScheduleResult{status: :scheduled, revision: 1}} =
             EventLog.schedule_append("trial:v1", due, "v1", %TrialEnded{ends_at: "later"},
               client: client
             )

    :ok = Testing.advance_time(client, 14 * 86_400 - 1)
    refute_appended(client, TrialEnded, event_source_id: "v1")

    :ok = Testing.advance_time(client, 1)
    assert_appended(client, %TrialEnded{ends_at: "later"}, event_source_id: "v1", count: 1)
  end

  test "the event occurred when it was due, and reactors see it", %{client: client, due: due} do
    {:ok, _} = EventLog.schedule_append("trial:v1", due, "v1", %TrialEnded{}, client: client)

    :ok = Testing.set_time(client, DateTime.add(due, 3_600, :second))

    assert_appended(client, TrialEndNoted, event_source_id: "v1", count: 1)

    [event | _] = Testing.appended_events(client, "v1")
    assert {:ok, occurred, _offset} = DateTime.from_iso8601(event.context.occurred)
    assert DateTime.compare(occurred, due) == :eq
  end

  test "a schedule that is due when it is scheduled is appended at once", %{
    client: client,
    start: start
  } do
    {:ok, %ScheduleResult{status: :scheduled}} =
      EventLog.schedule_append("k", DateTime.add(start, -60, :second), "v1", %TrialEnded{},
        client: client
      )

    assert_appended(client, TrialEnded, event_source_id: "v1", count: 1)
  end

  test "scheduling the same content again changes nothing, and new content replaces a pending schedule",
       %{
         client: client,
         due: due
       } do
    {:ok, %ScheduleResult{revision: 1}} =
      EventLog.schedule_append("k", due, "v1", %TrialEnded{ends_at: "a"}, client: client)

    assert {:ok, %ScheduleResult{status: :already_scheduled, revision: 1}} =
             EventLog.schedule_append("k", due, "v1", %TrialEnded{ends_at: "a"}, client: client)

    assert {:ok, %ScheduleResult{status: :scheduled, revision: 2}} =
             EventLog.schedule_append("k", due, "v1", %TrialEnded{ends_at: "b"}, client: client)

    :ok = Testing.advance_time(client, 15 * 86_400)
    assert_appended(client, TrialEnded, event_source_id: "v1", count: 1)
    assert_appended(client, %TrialEnded{ends_at: "b"}, event_source_id: "v1")
  end

  test "a cancelled schedule never appends, and cancelling again says so", %{
    client: client,
    due: due
  } do
    {:ok, _} = EventLog.schedule_append("k", due, "v1", %TrialEnded{}, client: client)

    assert {:ok, %CancelResult{status: :cancelled} = cancelled} =
             EventLog.cancel_scheduled_append("k", client: client)

    assert CancelResult.cancelled?(cancelled)

    assert {:ok, %CancelResult{status: :already_cancelled}} =
             EventLog.cancel_scheduled_append("k", client: client)

    assert {:ok, %CancelResult{status: :not_found}} =
             EventLog.cancel_scheduled_append("unknown", client: client)

    :ok = Testing.advance_time(client, 30 * 86_400)
    refute_appended(client, TrialEnded, event_source_id: "v1")
  end

  test "a delivered schedule cannot be cancelled, and a key can be scheduled again after it ended",
       %{
         client: client,
         due: due
       } do
    {:ok, _} = EventLog.schedule_append("k", due, "v1", %TrialEnded{}, client: client)
    :ok = Testing.set_time(client, due)

    assert {:ok, %CancelResult{status: :delivered}} =
             EventLog.cancel_scheduled_append("k", client: client)

    assert {:ok, %ScheduleResult{status: :scheduled, revision: 2}} =
             EventLog.schedule_append(
               "k",
               DateTime.add(due, 86_400, :second),
               "v1",
               %TrialEnded{},
               client: client
             )
  end

  test "reads a schedule by key and lists schedules by event source and state", %{
    client: client,
    due: due
  } do
    {:ok, _} = EventLog.schedule_append("a", due, "v1", %TrialEnded{}, client: client)

    {:ok, _} =
      EventLog.schedule_append("b", DateTime.add(due, 60, :second), "v2", %TrialEnded{},
        client: client
      )

    {:ok, _} =
      EventLog.schedule_append("c", DateTime.add(due, 120, :second), "v1", %TrialEnded{},
        client: client
      )

    {:ok, _} = EventLog.cancel_scheduled_append("c", client: client)

    assert {:ok, %ScheduledAppend{key: "a", state: :pending, revision: 1, due: ^due}} =
             EventLog.get_scheduled_append("a", client: client)

    assert {:ok, nil} = EventLog.get_scheduled_append("unknown", client: client)

    assert {:ok, [%{key: "a"}, %{key: "b"}, %{key: "c"}]} =
             EventLog.get_scheduled_appends(client: client)

    assert {:ok, [%{key: "a"}, %{key: "c"}]} =
             EventLog.get_scheduled_appends(client: client, event_source_id: "v1")

    assert {:ok, [%{key: "c", state: :cancelled}]} =
             EventLog.get_scheduled_appends(client: client, state: :cancelled)

    assert {:ok, [%{key: "a"}]} = EventLog.get_scheduled_appends(client: client, limit: 1)

    :ok = Testing.set_time(client, due)

    assert {:ok, %ScheduledAppend{state: :delivered, sequence_number: number, ended_at: ended_at}} =
             EventLog.get_scheduled_append("a", client: client)

    assert is_integer(number)
    assert ended_at == due
  end

  test "rejects an event type the kernel was not given, and stores nothing", %{
    client: client,
    due: due
  } do
    assert {:ok, %ScheduleResult{status: :rejected, revision: 0, errors: [error]}} =
             EventLog.schedule_append("k", due, "v1", %NotRegistered{}, client: client)

    assert error =~ "not registered"
    assert {:ok, []} = EventLog.get_scheduled_appends(client: client)
  end

  test "a refused delivery ends the schedule as failed with its reason", %{
    client: client,
    due: due
  } do
    :ok = EventLog.append("v1", %UniqueTrial{}, client: client)
    {:ok, _} = EventLog.schedule_append("k", due, "v1", %UniqueTrial{}, client: client)

    :ok = Testing.set_time(client, due)

    assert {:ok, %ScheduledAppend{state: :failed, last_error: error, attempts: 1}} =
             EventLog.get_scheduled_append("k", client: client)

    assert error =~ "TestingOneTrial"

    assert {:ok, %CancelResult{status: :failed}} =
             EventLog.cancel_scheduled_append("k", client: client)

    assert_appended(client, UniqueTrial, event_source_id: "v1", count: 1)
  end

  test "the kernel's clock starts at the real time and only moves when told", %{client: client} do
    {:ok, fresh} = Testing.start_supervised_client(event_types: [TrialEnded])
    on_exit(fn -> Testing.stop_supervised_client(fresh) end)
    kernel = Testing.kernel_for(fresh)
    before = DateTime.utc_now()

    now = Cratis.Chronicle.Testing.InMemoryKernel.now(kernel)

    assert DateTime.diff(now, before, :second) in -5..5
    Process.sleep(20)
    assert Cratis.Chronicle.Testing.InMemoryKernel.now(kernel) == now
    :ok = Testing.advance_time(fresh, 90)
    assert DateTime.diff(Cratis.Chronicle.Testing.InMemoryKernel.now(kernel), now, :second) == 90
    assert client != fresh
  end
end
