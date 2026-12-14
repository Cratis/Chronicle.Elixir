# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventSequences.AppendWithSchedulesWireTest do
  use Cratis.Chronicle.AppendWireCase

  alias Cratis.Chronicle.Contracts.Clients.CompatibilityResponse
  alias Cratis.Chronicle.EventSequences.EventForEventSourceId
  alias Cratis.Chronicle.EventSequences.ScheduledAppends.ScheduleResult
  alias Cratis.Chronicle.EventSequences.ScheduledEvent

  @due ~U[2026-12-15 10:00:00Z]

  defp advertise(capabilities) do
    put_response(:compatibility_response, %CompatibilityResponse{
      IsCompatible: true,
      ServerVersion: "19.245.0",
      ServerProtocolVersion: "19.245.0",
      Capabilities: capabilities
    })
  end

  setup do
    advertise(["scheduled-appends", "append-with-schedules"])
    :ok
  end

  defp events,
    do: [
      %EventForEventSourceId{event_source_id: "vessel-1", event: %Event{some_value: "granted"}}
    ]

  defp schedules,
    do: [ScheduledEvent.new("trial:vessel-1", @due, "vessel-1", %Event{some_value: "expired"})]

  test "sends the events and the schedules in one request", %{opts: opts} do
    put_response(:append_payload,
      IsSuccess: true,
      SequenceNumbers: [4],
      Schedules: [%Wire.ScheduleAppendResult{Status: :Scheduled, Revision: 1}]
    )

    assert {:ok, [%ScheduleResult{status: :scheduled, revision: 1}]} =
             EventLog.append_many_with_schedules(events(), schedules(), opts)

    assert %Wire.AppendManyForEventSourcesRequest{
             Events: [%Wire.EventForEventSourceId{EventSourceId: "vessel-1"}],
             Schedules: [
               %Wire.ScheduledEvent{
                 Key: "trial:vessel-1",
                 Due: %Wire.SerializableDateTimeOffset{Value: "2026-12-15T10:00:00Z"},
                 Event: %Wire.EventForEventSourceIdWithNamedTags{
                   EventSourceId: "vessel-1",
                   EventType: %Wire.EventType{Id: "append-wire-event"},
                   Content: content
                 }
               }
             ]
           } = take_request()

    assert content =~ "expired"
  end

  test "reports a refusal of the schedules with its reasons", %{opts: opts} do
    put_response(:append_payload,
      IsSuccess: false,
      HasErrors: true,
      Errors: ["SchedulesRefused", "Scheduled append 'trial:vessel-1': invalid"]
    )

    assert {:error, {:append_errors, ["SchedulesRefused", _reason]}} =
             EventLog.append_many_with_schedules(events(), schedules(), opts)
  end

  test "refuses a kernel without the capability and sends nothing", %{opts: opts} do
    advertise(["scheduled-appends"])

    assert {:error, :scheduled_appends_not_supported} =
             EventLog.append_many_with_schedules(events(), schedules(), opts)

    refute_received {:wire_request, %Wire.AppendManyForEventSourcesRequest{}}
  end

  test "an append without schedules does not need the capability", %{opts: opts} do
    advertise([])
    assert :ok = EventLog.append_many_for_event_sources(events(), opts)
  end
end
