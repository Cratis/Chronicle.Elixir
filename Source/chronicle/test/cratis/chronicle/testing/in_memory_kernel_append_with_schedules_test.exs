# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.InMemoryKernelAppendWithSchedulesTest do
  use ExUnit.Case, async: true

  import Cratis.Chronicle.Testing.Assertions

  alias Cratis.Chronicle.EventSequences.EventLog
  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias Cratis.Chronicle.EventSequences.ScheduledAppends.ScheduleResult
  alias Cratis.Chronicle.EventSequences.ScheduledEvent
  alias Cratis.Chronicle.Testing

  defmodule TrialGranted do
    use Cratis.Chronicle.Events.EventType, id: "testing-awc-trial-granted"

    schema do
      field :days, :integer, default: 0
    end
  end

  defmodule TrialExpired do
    use Cratis.Chronicle.Events.EventType, id: "testing-awc-trial-expired"

    schema do
      field :ends_at, :string, default: nil
    end
  end

  defmodule NotRegistered do
    use Cratis.Chronicle.Events.EventType, id: "testing-awc-not-registered"

    schema do
    end
  end

  defmodule OneTrial do
    use Cratis.Chronicle.Events.EventType, id: "testing-awc-one-trial"

    unique_event_type(name: "TestingAwcOneTrial")

    schema do
    end
  end

  setup do
    {:ok, client} =
      Testing.start_supervised_client(event_types: [TrialGranted, TrialExpired, OneTrial])

    on_exit(fn -> Testing.stop_supervised_client(client) end)
    start = ~U[2026-12-01 10:00:00Z]
    :ok = Testing.set_time(client, start)
    %{client: client, due: DateTime.add(start, 14 * 86_400, :second)}
  end

  defp granted(id),
    do: %EventForEventSourceId{event_source_id: id, event: %TrialGranted{days: 14}}

  test "appends the events at once and the scheduled event when it is due", %{
    client: client,
    due: due
  } do
    assert {:ok, [%ScheduleResult{status: :scheduled, revision: 1}]} =
             EventLog.append_many_with_schedules(
               [granted("v1")],
               [ScheduledEvent.new("trial:v1", due, "v1", %TrialExpired{ends_at: "later"})],
               client: client
             )

    assert_appended(client, %TrialGranted{days: 14}, event_source_id: "v1", count: 1)
    refute_appended(client, TrialExpired, event_source_id: "v1")

    :ok = Testing.advance_time(client, 14 * 86_400)
    assert_appended(client, %TrialExpired{ends_at: "later"}, event_source_id: "v1", count: 1)
  end

  test "replaces the pending schedule of the same key, so the old end never appends", %{
    client: client,
    due: due
  } do
    {:ok, _} =
      EventLog.append_many_with_schedules(
        [granted("v1")],
        [ScheduledEvent.new("trial:v1", due, "v1", %TrialExpired{ends_at: "first"})],
        client: client
      )

    later = DateTime.add(due, 30 * 86_400, :second)

    assert {:ok, [%ScheduleResult{status: :scheduled, revision: 2}]} =
             EventLog.append_many_with_schedules(
               [granted("v1")],
               [ScheduledEvent.new("trial:v1", later, "v1", %TrialExpired{ends_at: "second"})],
               client: client
             )

    :ok = Testing.advance_time(client, 14 * 86_400)
    refute_appended(client, TrialExpired, event_source_id: "v1")

    :ok = Testing.advance_time(client, 30 * 86_400)
    assert_appended(client, %TrialExpired{ends_at: "second"}, event_source_id: "v1", count: 1)
  end

  test "an event that is already due is appended at once", %{client: client, due: due} do
    past = DateTime.add(due, -30 * 86_400, :second)

    assert {:ok, [%ScheduleResult{status: :scheduled}]} =
             EventLog.append_many_with_schedules(
               [granted("v1")],
               [ScheduledEvent.new("trial:v1", past, "v1", %TrialExpired{ends_at: "now"})],
               client: client
             )

    assert_appended(client, %TrialExpired{ends_at: "now"}, event_source_id: "v1", count: 1)
  end

  test "a refused event schedules nothing", %{client: client, due: due} do
    :ok = EventLog.append("v1", %OneTrial{}, client: client)

    assert {:error, {:constraint_violations, _}} =
             EventLog.append_many_with_schedules(
               [%EventForEventSourceId{event_source_id: "v1", event: %OneTrial{}}],
               [ScheduledEvent.new("trial:v1", due, "v1", %TrialExpired{ends_at: "later"})],
               client: client
             )

    assert {:ok, nil} = EventLog.get_scheduled_append("trial:v1", client: client)
  end

  test "a schedule the kernel refuses appends nothing", %{client: client, due: due} do
    assert {:error, {:append_errors, ["SchedulesRefused" | reasons]}} =
             EventLog.append_many_with_schedules(
               [granted("v1")],
               [ScheduledEvent.new("trial:v1", due, "v1", %NotRegistered{})],
               client: client
             )

    assert Enum.any?(reasons, &String.contains?(&1, "not registered"))
    refute_appended(client, TrialGranted, event_source_id: "v1")
    assert {:ok, nil} = EventLog.get_scheduled_append("trial:v1", client: client)
  end

  test "a key twice in one append is refused before anything is sent", %{client: client, due: due} do
    assert {:error, :duplicate_schedule_key} =
             EventLog.append_many_with_schedules(
               [granted("v1")],
               [
                 ScheduledEvent.new("trial:v1", due, "v1", %TrialExpired{ends_at: "a"}),
                 ScheduledEvent.new("trial:v1", due, "v1", %TrialExpired{ends_at: "b"})
               ],
               client: client
             )

    refute_appended(client, TrialGranted, event_source_id: "v1")
  end

  test "an append that carries schedules needs an event", %{client: client, due: due} do
    assert {:error, :events_required} =
             EventLog.append_many_with_schedules(
               [],
               [ScheduledEvent.new("trial:v1", due, "v1", %TrialExpired{ends_at: "later"})],
               client: client
             )
  end
end
