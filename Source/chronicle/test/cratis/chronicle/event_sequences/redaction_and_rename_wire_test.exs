# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventSequences.RedactionAndRenameWireTest do
  use Cratis.Chronicle.AppendWireCase, async: true

  for command <- [:redact, :redact_for_event_source, :rename_identity] do
    test "#{command} reports that the kernel did not authorize it", %{opts: opts} do
      put_response(:envelope, IsAuthorized: false, AuthorizationFailureReason: "missing role")

      assert {:error, {:unauthorized, "missing role"}} = run(unquote(command), opts)
    end

    test "#{command} reports that the kernel failed it", %{opts: opts} do
      put_response(:envelope, ExceptionMessages: ["storage unavailable"])

      assert {:error, {:exception, ["storage unavailable"]}} = run(unquote(command), opts)
    end

    test "#{command} returns :ok when the kernel accepted it", %{opts: opts} do
      assert :ok = run(unquote(command), opts)
    end
  end

  for command <- [:redact, :redact_for_event_source] do
    test "#{command} reports that the kernel found the request invalid", %{opts: opts} do
      validation = %Wire.ValidationResult{Message: "A reason for the redaction is required."}
      put_response(:envelope, ValidationResults: [validation])

      assert {:error, {:validation_results, [^validation]}} = run(unquote(command), opts)
    end
  end

  test "redact_for_event_source sends the ids of the event types", %{opts: opts} do
    :ok = run(:redact_for_event_source, opts)

    assert %Wire.RedactForEventSourceRequest{EventTypes: ["append-wire-event"]} = take_request()
  end

  defp run(:redact, opts), do: EventLog.redact(42, "erasure", opts)

  defp run(:redact_for_event_source, opts),
    do: EventLog.redact_for_event_source("source", "erasure", [Event], opts)

  defp run(:rename_identity, opts),
    do: Cratis.Chronicle.Identities.rename("subject", "New name", opts)
end
