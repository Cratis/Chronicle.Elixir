# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventSequences.ScheduleAppendWireTest do
  use Cratis.Chronicle.AppendWireCase

  alias Cratis.Chronicle.Contracts.Clients.CompatibilityResponse
  alias Cratis.Chronicle.EventSequences.{EventSequence, ScheduledAppend}
  alias Cratis.Chronicle.EventSequences.ScheduledAppends.{CancelResult, ScheduleResult}

  @due ~U[2026-12-15 10:00:00Z]

  defp advertise(capabilities) do
    put_response(:compatibility_response, %CompatibilityResponse{
      IsCompatible: true,
      ServerVersion: "19.244.0",
      ServerProtocolVersion: "19.244.0",
      Capabilities: capabilities
    })
  end

  setup do
    advertise(["scheduled-appends"])
    :ok
  end

  test "sends the key, the due time, the event source and the event", %{opts: opts} do
    put_response(:schedule, %Wire.ScheduleAppendResponse{Status: :Scheduled, Revision: 1})

    assert {:ok, %ScheduleResult{status: :scheduled, revision: 1, errors: []} = result} =
             EventLog.schedule_append(
               "trial:vessel-1",
               @due,
               "vessel-1",
               %Event{some_value: "x"},
               opts
             )

    assert ScheduleResult.scheduled?(result)

    assert %Wire.ScheduleAppendRequest{
             EventStore: "store",
             Namespace: "namespace",
             EventSequenceId: "event-log",
             Key: "trial:vessel-1",
             Due: %Wire.SerializableDateTimeOffset{Value: "2026-12-15T10:00:00Z"},
             EventSourceId: "vessel-1",
             EventType: %Wire.EventType{Id: "append-wire-event"},
             Content: content
           } = take_request()

    assert content =~ "some_value" or content =~ "someValue"
  end

  test "carries tags, routing and occurred, and honours namespace and event sequence id", %{
    opts: opts
  } do
    put_response(:schedule, %Wire.ScheduleAppendResponse{Status: :Scheduled, Revision: 2})

    opts =
      Keyword.merge(opts,
        tags: ["a"],
        event_stream_id: "stream",
        occurred: ~U[2026-12-01 09:00:00Z],
        namespace: "other-ns",
        event_sequence_id: "outbox"
      )

    assert {:ok, %ScheduleResult{revision: 2}} =
             EventLog.schedule_append("k", @due, "s", %Event{some_value: "x"}, opts)

    assert %Wire.ScheduleAppendRequest{
             Namespace: "other-ns",
             EventSequenceId: "outbox",
             Tags: ["a"],
             EventStreamId: "stream",
             Occurred: %Wire.SerializableDateTimeOffset{Value: "2026-12-01T09:00:00Z"}
           } = take_request()
  end

  test "reports each outcome of scheduling", %{opts: opts} do
    for {wire, status} <- [
          {:AlreadyScheduled, :already_scheduled},
          {:SCHEDULE_APPEND_STATUS_Delivering, :delivering},
          {:Rejected, :rejected}
        ] do
      put_response(:schedule, %Wire.ScheduleAppendResponse{
        Status: wire,
        Revision: 0,
        Errors: ["not registered"]
      })

      assert {:ok, %ScheduleResult{status: ^status, errors: ["not registered"]}} =
               EventLog.schedule_append("k", @due, "s", %Event{some_value: "x"}, opts)
    end

    assert {:ok, %ScheduleResult{status: :already_scheduled} = already} =
             (
               put_response(:schedule, %Wire.ScheduleAppendResponse{
                 Status: :AlreadyScheduled,
                 Revision: 4
               })

               EventLog.schedule_append("k", @due, "s", %Event{some_value: "x"}, opts)
             )

    assert ScheduleResult.scheduled?(already)
  end

  test "refuses a kernel without the capability and sends nothing", %{opts: opts} do
    advertise([])

    assert {:error, :scheduled_appends_not_supported} =
             EventLog.schedule_append("k", @due, "s", %Event{some_value: "x"}, opts)

    assert {:error, :scheduled_appends_not_supported} =
             EventLog.cancel_scheduled_append("k", opts)

    assert {:error, :scheduled_appends_not_supported} = EventLog.get_scheduled_append("k", opts)
    assert {:error, :scheduled_appends_not_supported} = EventLog.get_scheduled_appends(opts)

    refute_received {:wire_request, %Wire.ScheduleAppendRequest{}}
  end

  test "refuses a struct that is not an event type", %{opts: opts} do
    assert {:error, {:unknown_event_type, __MODULE__.NotAnEvent}} =
             EventLog.schedule_append("k", @due, "s", struct(__MODULE__.NotAnEvent, []), opts)
  end

  test "surfaces an unauthorized result as an error", %{opts: opts} do
    put_response(:schedule_envelope, IsAuthorized: false, AuthorizationFailureReason: "nope")

    assert {:error, {:unauthorized, "nope"}} =
             EventLog.schedule_append("k", @due, "s", %Event{some_value: "x"}, opts)
  end

  test "cancels by key and reports every outcome", %{opts: opts} do
    for {wire, status} <- [
          {:CANCEL_SCHEDULED_APPEND_STATUS_Cancelled, :cancelled},
          {:NotFound, :not_found},
          {:CANCEL_SCHEDULED_APPEND_STATUS_Delivered, :delivered},
          {:CANCEL_SCHEDULED_APPEND_STATUS_Delivering, :delivering},
          {:CANCEL_SCHEDULED_APPEND_STATUS_Failed, :failed},
          {:AlreadyCancelled, :already_cancelled}
        ] do
      put_response(:cancel, %Wire.CancelScheduledAppendResponse{Status: wire})

      assert {:ok, %CancelResult{status: ^status} = result} =
               EventLog.cancel_scheduled_append("trial:vessel-1", opts)

      assert CancelResult.cancelled?(result) == status in [:cancelled, :already_cancelled]

      assert %Wire.CancelScheduledAppendRequest{
               EventStore: "store",
               Namespace: "namespace",
               EventSequenceId: "event-log",
               Key: "trial:vessel-1"
             } = take_request()
    end
  end

  test "gets a scheduled append, or nil when the key has none", %{opts: opts} do
    put_response(:scheduled_append, %Wire.ScheduledAppendSnapshotResponse{
      EventSequenceId: "event-log",
      Key: "trial:vessel-1",
      Revision: 2,
      EventSourceId: "vessel-1",
      EventType: "append-wire-event+1",
      Due: %Wire.SerializableDateTimeOffset{Value: "2026-12-15T10:00:00Z"},
      State: :SCHEDULED_APPEND_STATE_Delivered,
      ScheduledAt: %Wire.SerializableDateTimeOffset{Value: "2026-12-01T10:00:00Z"},
      Attempts: 1,
      EndedAt: %Wire.SerializableDateTimeOffset{Value: "2026-12-15T10:00:01Z"},
      SequenceNumber: 42,
      LastError: ""
    })

    assert {:ok,
            %ScheduledAppend{
              key: "trial:vessel-1",
              revision: 2,
              state: :delivered,
              due: ~U[2026-12-15 10:00:00Z],
              ended_at: ~U[2026-12-15 10:00:01Z],
              sequence_number: 42,
              last_error: nil,
              next_attempt: nil
            }} = EventLog.get_scheduled_append("trial:vessel-1", opts)

    put_response(:scheduled_append, nil)
    assert {:ok, nil} = EventLog.get_scheduled_append("unknown", opts)
  end

  test "a schedule that has not been delivered has no sequence number", %{opts: opts} do
    put_response(:scheduled_append, %Wire.ScheduledAppendSnapshotResponse{
      Key: "k",
      Revision: 1,
      EventSourceId: "s",
      EventType: "t",
      State: :SCHEDULED_APPEND_STATE_Pending,
      SequenceNumber: 0
    })

    assert {:ok, %ScheduledAppend{state: :pending, sequence_number: nil}} =
             EventLog.get_scheduled_append("k", opts)
  end

  test "lists scheduled appends narrowed by event source, state and limit", %{opts: opts} do
    put_response(:scheduled_appends, [
      %Wire.ScheduledAppendSnapshotResponse{
        Key: "a",
        Revision: 1,
        EventSourceId: "vessel-1",
        EventType: "t",
        State: :SCHEDULED_APPEND_STATE_Pending
      }
    ])

    assert {:ok, [%ScheduledAppend{key: "a", state: :pending}]} =
             EventLog.get_scheduled_appends(
               Keyword.merge(opts, event_source_id: "vessel-1", state: :failed, limit: 5)
             )

    assert %Wire.GetScheduledAppendsRequest{
             EventSourceId: "vessel-1",
             State: :SCHEDULED_APPEND_STATE_FILTER_Failed,
             Limit: 5
           } = take_request()

    assert {:ok, _} = EventLog.get_scheduled_appends(opts)

    assert %Wire.GetScheduledAppendsRequest{EventSourceId: "", State: :Any, Limit: 0} =
             take_request()
  end

  test "is available on an event sequence handle", %{opts: opts} do
    put_response(:schedule, %Wire.ScheduleAppendResponse{Status: :Scheduled, Revision: 1})
    sequence = EventSequence.new("inbox", opts)

    assert {:ok, %ScheduleResult{status: :scheduled}} =
             EventSequence.schedule_append(sequence, "k", @due, "s", %Event{some_value: "x"})

    assert %Wire.ScheduleAppendRequest{EventSequenceId: "inbox"} = take_request()

    put_response(:cancel, %Wire.CancelScheduledAppendResponse{Status: :AlreadyCancelled})

    assert {:ok, %CancelResult{status: :already_cancelled}} =
             EventSequence.cancel_scheduled_append(sequence, "k")

    assert %Wire.CancelScheduledAppendRequest{EventSequenceId: "inbox"} = take_request()
  end

  defmodule NotAnEvent do
    defstruct [:value]
  end
end
