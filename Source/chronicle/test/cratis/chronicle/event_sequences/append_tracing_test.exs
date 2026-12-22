# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventSequences.AppendTracingTest do
  use Cratis.Chronicle.AppendWireCase, async: false

  alias Cratis.Chronicle.Contracts.Clients.CompatibilityResponse
  alias Cratis.Chronicle.EventSequences.ScheduledEvent

  @scope "Cratis.Chronicle.Client"
  @due ~U[2026-12-15 10:00:00Z]
  @correlation_id "00112233-4455-6677-8899-aabbccddeeff"
  @private_detail "not for tracing"

  defmodule Tracer do
    require Record

    Record.defrecordp(
      :span_ctx,
      Record.extract(:span_ctx, from_lib: "opentelemetry_api/include/opentelemetry.hrl")
    )

    def with_span(_context, _tracer, name, %{kind: kind}, fun) do
      send(self(), {:span, name, kind})
      fun.(span_ctx(is_recording: true, span_sdk: {__MODULE__, nil}))
    end

    def set_attributes(_span, attributes) do
      send(self(), {:span_attributes, attributes})
      true
    end

    def set_status(_span, status) do
      send(self(), {:span_status, status})
      true
    end
  end

  setup do
    version = :cratis_chronicle |> Application.spec(:vsn) |> to_string()
    # The API's public set_tracer/2 cannot install a tracer for a versioned scope.
    key = {:opentelemetry, :global, :tracer, {@scope, version, ""}}
    original = :persistent_term.get(key, nil)
    :persistent_term.put(key, {Tracer, nil})

    on_exit(fn ->
      if original, do: :persistent_term.put(key, original), else: :persistent_term.erase(key)
    end)

    put_response(:compatibility_response, %CompatibilityResponse{
      IsCompatible: true,
      ServerVersion: "19.245.0",
      ServerProtocolVersion: "19.245.0",
      Capabilities: ["scheduled-appends", "append-with-schedules"]
    })

    :ok
  end

  for {entry_point, operation, error_class} <- [
        {:append, "append", "unauthorized"},
        {:append_many, "append_many", "append_errors"},
        {:append_many_with_result, "append_many", "Cratis.Chronicle.EventSequences.AppendResult"},
        {:append_many_for_event_sources, "append_many", "append_errors"},
        {:commit, "append_many", "commit_rejected"},
        {:schedule_append, "schedule_append", "unauthorized"},
        {:append_many_with_schedules, "append_many", "append_errors"}
      ] do
    test "#{entry_point} emits a client span with redacted error status", %{opts: opts} do
      entry_point = unquote(entry_point)
      operation = unquote(operation)
      error_class = unquote(error_class)
      span_name = "cratis.chronicle.client.event_sequence." <> operation
      opts = Keyword.merge(opts, namespace: "override", correlation_id: @correlation_id)

      reject_at_kernel(entry_point)
      assert {:error, _} = rejected_append(entry_point, opts)
      assert_received {:span, ^span_name, :client}

      attributes = span_attributes(operation)
      assert_received {:span_attributes, ^attributes}
      assert_received {:span_status, {:status, :error, ^error_class}}
      refute_received {:span, _, _}
    end
  end

  defp span_attributes(operation) do
    attributes = %{
      "cratis.event_store.name" => "store",
      "cratis.event_store.namespace" => "override",
      "cratis.event_sequence.id" => "event-log",
      "cratis.correlation_id" => @correlation_id
    }

    if operation == "append_many",
      do: Map.put(attributes, "cratis.event.count", 2),
      else: Map.put(attributes, "cratis.event_type.id", "append-wire-event")
  end

  defp reject_at_kernel(entry_point) when entry_point in [:append, :schedule_append] do
    envelope = if entry_point == :append, do: :envelope, else: :schedule_envelope
    put_response(envelope, IsAuthorized: false, AuthorizationFailureReason: @private_detail)
  end

  defp reject_at_kernel(_entry_point) do
    put_response(:append_payload, IsSuccess: false, Errors: [@private_detail])
  end

  defp rejected_append(:append, opts), do: append(:single, opts)

  defp rejected_append(:append_many, opts),
    do: EventLog.append_many("source", [event(), event()], opts)

  defp rejected_append(:append_many_with_result, opts),
    do: EventLog.append_many_with_result("source", [event(), event()], opts)

  defp rejected_append(:append_many_for_event_sources, opts),
    do: EventLog.append_many_for_event_sources(entries(), opts)

  defp rejected_append(:commit, opts) do
    unit = UnitOfWork.begin(correlation_id: @correlation_id)

    try do
      :ok = EventLog.append_many("source", [event(), event()], opts)
      result = UnitOfWork.commit(unit)
      assert UnitOfWork.is_completed?(unit)
      assert result == {:error, {:append_errors, [@private_detail]}}
      result
    after
      unless UnitOfWork.is_completed?(unit), do: UnitOfWork.rollback(unit)
      Agent.stop(unit)
    end
  end

  defp rejected_append(:schedule_append, opts),
    do: EventLog.schedule_append("schedule", @due, "source", event(), opts)

  defp rejected_append(:append_many_with_schedules, opts),
    do:
      EventLog.append_many_with_schedules(
        entries(),
        [ScheduledEvent.new("schedule", @due, "source", event())],
        opts
      )

  defp event, do: %Event{some_value: @private_detail}

  defp entries do
    for source <- ["source-1", "source-2"] do
      %EventForEventSourceId{event_source_id: source, event: event()}
    end
  end
end
