# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.SecretsTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Contracts.Secrets, as: Wire
  alias Cratis.Chronicle.Secrets
  alias Cratis.Chronicle.Secrets.SecretDescription

  defmodule Interceptor do
    # Answers the Secrets service in process: requests go through the real generated stub, the
    # request is reported to the spec and the reply is the envelope the kernel sends.
    def call(stream, request, _next, opts) do
      request = request.__struct__.decode(request.__struct__.encode(request))
      send(Keyword.fetch!(opts, :owner), {:request, request})
      reply = Keyword.fetch!(opts, :reply).(request)

      if match?({:envelope, _}, reply) do
        {:envelope, response} = reply
        {:ok, response.__struct__.decode(response.__struct__.encode(response))}
      else
        respond(stream, reply)
      end
    end

    defp respond(stream, reply) do
      field = if Map.has_key?(struct(stream.response_mod), :Response), do: :Response, else: :Data
      response = struct(stream.response_mod, [{:IsAuthorized, true}, {field, reply}])
      {:ok, response.__struct__.decode(response.__struct__.encode(response))}
    end
  end

  defp start_client(reply) do
    channel = %GRPC.Channel{
      host: "secrets-test",
      port: 0,
      adapter_payload: %{conn_pid: self()},
      interceptors: [{Interceptor, [owner: self(), reply: reply]}]
    }

    connection =
      start_supervised!(
        {Cratis.Chronicle.Connections.Connection,
         connect_fun: fn _, _ -> {:ok, channel} end, disconnect_fun: fn _ -> :ok end}
      )

    :ok = Cratis.Chronicle.Connections.Connection.connect(connection)
    client = make_ref()

    :persistent_term.put({Cratis.Chronicle.Client, client}, %{
      connection: connection,
      event_store: "store",
      namespace: "tenant-a"
    })

    on_exit(fn -> :persistent_term.erase({Cratis.Chronicle.Client, client}) end)
    [client: client]
  end

  # A command with no payload is answered by its envelope alone.
  defp accepted(_request), do: nil

  describe "set" do
    test "defaults to the event store scope, which has no namespace" do
      opts = start_client(&accepted/1)

      assert :ok = Secrets.set("orders-api-key", "the-value", opts)

      assert_receive {:request,
                      %Wire.SetSecretRequest{
                        EventStore: "store",
                        Namespace: "",
                        Name: "orders-api-key",
                        Value: "the-value"
                      }}
    end

    test "the namespace scope is the namespace the client works in" do
      opts = start_client(&accepted/1)

      assert :ok = Secrets.set("orders-api-key", "v", [{:scope, :namespace} | opts])

      assert_receive {:request,
                      %Wire.SetSecretRequest{Namespace: "tenant-a", EventStore: "store"}}
    end

    test "the global scope is its own command without an event store" do
      opts = start_client(&accepted/1)

      assert :ok = Secrets.set("shared", "v", [{:scope, :global} | opts])
      assert_receive {:request, %Wire.SetGlobalSecretRequest{Name: "shared", Value: "v"}}
    end

    test "a refusal is returned without repeating the value" do
      opts =
        start_client(fn _ ->
          {:envelope,
           %Wire.CommandResult{
             IsAuthorized: true,
             ValidationResults: [
               %Wire.ValidationResult{Severity: :Error, Message: "The secret name is not valid."}
             ]
           }}
        end)

      assert {:error,
              {:validation_results, [%{Message: "The secret name is not valid."}]} = error} =
               Secrets.set("bad/name", "hunter2-the-value", opts)

      refute inspect(error) =~ "hunter2-the-value"
    end

    test "an unknown scope is refused before anything is sent" do
      opts = start_client(&accepted/1)

      assert_raise ArgumentError, ~r/:event_store, :namespace or :global/, fn ->
        Secrets.set("n", "v", [{:scope, :tenant} | opts])
      end

      refute_receive {:request, _}
    end
  end

  describe "remove" do
    test "says whether the secret existed, per scope" do
      opts = start_client(fn _ -> true end)

      assert {:ok, true} = Secrets.remove("k", opts)
      assert_receive {:request, %Wire.RemoveSecretRequest{Namespace: "", Name: "k"}}

      assert {:ok, true} = Secrets.remove("k", [{:scope, :namespace} | opts])
      assert_receive {:request, %Wire.RemoveSecretRequest{Namespace: "tenant-a"}}

      assert {:ok, true} = Secrets.remove("k", [{:scope, :global} | opts])
      assert_receive {:request, %Wire.RemoveGlobalSecretRequest{Name: "k"}}
    end

    test "a secret that was not there is false" do
      opts = start_client(fn _ -> false end)
      assert {:ok, false} = Secrets.remove("missing", opts)
    end
  end

  describe "list" do
    test "returns names and scopes, never a value" do
      opts =
        start_client(fn _ ->
          [
            %Wire.SecretInformationResponse{
              Name: "a",
              Scope: :Global,
              Modified: %Wire.SerializableDateTimeOffset{Value: "2026-05-01T10:00:00+00:00"}
            },
            %Wire.SecretInformationResponse{Name: "b", Scope: :EventStore, EventStore: "store"},
            %Wire.SecretInformationResponse{
              Name: "c",
              Scope: :Namespace,
              EventStore: "store",
              Namespace: "tenant-a"
            }
          ]
        end)

      assert {:ok, [a, b, c]} = Secrets.list(opts)
      assert_receive {:request, %Wire.AllSecretsRequest{EventStore: "store"}}

      assert %SecretDescription{name: "a", scope: :global, modified: ~U[2026-05-01 10:00:00Z]} = a
      assert %SecretDescription{name: "b", scope: :event_store, event_store: "store"} = b
      assert %SecretDescription{name: "c", scope: :namespace, namespace: "tenant-a"} = c
      refute Enum.any?(Map.keys(a), &(&1 in [:value, :Value]))
    end
  end
end
