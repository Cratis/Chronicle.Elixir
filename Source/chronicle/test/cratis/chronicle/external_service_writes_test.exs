# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ExternalServiceWritesTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Contracts.ExternalServices.ExternalServiceEndpoint
  alias Cratis.Chronicle.ExternalServices.{Definition, DefinitionBuilder}

  defp http, do: DefinitionBuilder.http(DefinitionBuilder.new(), "https://customers.example.com")
  defp grpc, do: DefinitionBuilder.grpc(DefinitionBuilder.new(), "https://customers.example.com")

  defp wire(builder) do
    endpoint =
      builder
      |> DefinitionBuilder.build("svc", "svc")
      |> Definition.to_proto()
      |> Map.fetch!(:Endpoint)

    endpoint |> ExternalServiceEndpoint.encode() |> ExternalServiceEndpoint.decode()
  end

  describe "an HTTP service with write operations" do
    setup do
      builder =
        http()
        |> DefinitionBuilder.allow_writes()
        |> DefinitionBuilder.http_upsert("PutCustomer", :put, "/customers/{key}",
          headers: %{"X-Tenant" => "acme"}
        )
        |> DefinitionBuilder.http_remove("DeleteCustomer", "delete", "/customers/{key}",
          body: :empty
        )
        |> DefinitionBuilder.http_read("GetCustomer", :get, "/customers/{key}", body: :empty)

      {:ok, writes: Map.fetch!(wire(builder), :Writes)}
    end

    test "allows writes", %{writes: writes} do
      assert writes."AllowWrites"
    end

    test "sends the upsert with its verb, route, headers and read model body", %{writes: writes} do
      op = writes."Operations"["PutCustomer"]

      assert {op."Role", op."Method", op."Route", op."Headers", op."Body"} ==
               {:Upsert, "PUT", "/customers/{key}", %{"X-Tenant" => "acme"}, :ReadModel}
    end

    test "sends the remove with an empty body and the verb upper-cased", %{writes: writes} do
      op = writes."Operations"["DeleteCustomer"]
      assert {op."Role", op."Method", op."Body"} == {:Remove, "DELETE", :Empty}
    end

    test "sends the read", %{writes: writes} do
      op = writes."Operations"["GetCustomer"]
      assert {op."Role", op."Method", op."Route"} == {:Read, "GET", "/customers/{key}"}
    end

    test "sets no gRPC fields", %{writes: writes} do
      op = writes."Operations"["PutCustomer"]
      assert {op."KeyField", op."BodyField"} == {"", ""}
    end
  end

  describe "a gRPC service with write operations" do
    setup do
      builder =
        grpc()
        |> DefinitionBuilder.allow_writes()
        |> DefinitionBuilder.grpc_upsert(
          "Put",
          "customers.Customers/Put",
          "id",
          :idempotent,
          "customer"
        )
        |> DefinitionBuilder.grpc_remove(
          "Delete",
          "customers.Customers/Delete",
          "id",
          :not_idempotent
        )
        |> DefinitionBuilder.grpc_read("Get", "customers.Customers/Get", "id")

      {:ok, writes: Map.fetch!(wire(builder), :Writes)}
    end

    test "sends the upsert with its method, key field and body field", %{writes: writes} do
      op = writes."Operations"["Put"]

      assert {op."Role", op."Method", op."KeyField", op."BodyField"} ==
               {:Upsert, "customers.Customers/Put", "id", "customer"}
    end

    test "sends an empty body field when the read model is the request message", %{writes: writes} do
      assert writes."Operations"["Delete"]."BodyField" == ""
      assert writes."Operations"["Get"]."BodyField" == ""
    end

    test "sets no route and no headers", %{writes: writes} do
      op = writes."Operations"["Put"]
      assert {op."Route", op."Headers"} == {"", %{}}
    end

    test "has the roles remove and read", %{writes: writes} do
      assert {writes."Operations"["Delete"]."Role", writes."Operations"["Get"]."Role"} ==
               {:Remove, :Read}
    end
  end

  describe "a service that is only read" do
    test "carries no write part" do
      assert Map.fetch!(wire(http()), :Writes) == nil
    end
  end

  describe "operations declared without the permission" do
    test "are registered, with writes not allowed" do
      writes =
        http()
        |> DefinitionBuilder.http_read("Get", :get, "/c/{key}")
        |> wire()
        |> Map.fetch!(:Writes)

      assert {writes."AllowWrites", map_size(writes."Operations")} == {false, 1}
    end
  end

  describe "refusals when building" do
    test "an HTTP operation on a gRPC service" do
      builder = DefinitionBuilder.http_upsert(grpc(), "Put", :put, "/c/{key}")

      assert_raise ArgumentError, ~r/declares the http operation "Put".*grpc endpoint/, fn ->
        build(builder)
      end
    end

    test "a gRPC operation on an HTTP service" do
      builder = DefinitionBuilder.grpc_upsert(http(), "Put", "a.B/C", "id", :idempotent)

      assert_raise ArgumentError, ~r/declares the grpc operation "Put".*http endpoint/, fn ->
        build(builder)
      end
    end

    test "operations on a database service" do
      builder =
        DefinitionBuilder.new()
        |> DefinitionBuilder.postgre_sql("h", "d", "u", "p")
        |> DefinitionBuilder.http_upsert("Put", :put, "/c/{key}")

      assert_raise ArgumentError, ~r/not an HTTP or gRPC endpoint/, fn -> build(builder) end
    end

    test "allowing writes on a database service" do
      builder =
        DefinitionBuilder.new()
        |> DefinitionBuilder.ms_sql("h", "d", "u", "p")
        |> DefinitionBuilder.allow_writes()

      assert_raise ArgumentError,
                   ~r/only an HTTP or gRPC external service can be written to/,
                   fn ->
                     build(builder)
                   end
    end

    test "a route without the key placeholder" do
      builder = DefinitionBuilder.http_upsert(http(), "Put", :put, "/customers")
      assert_raise ArgumentError, ~r/must contain '\{key\}'/, fn -> build(builder) end
    end

    test "an absolute route" do
      builder =
        DefinitionBuilder.http_upsert(http(), "Put", :put, "https://evil.example.com/{key}")

      assert_raise ArgumentError, ~r/must be relative/, fn -> build(builder) end
    end

    test "a method that is not an HTTP verb" do
      builder = DefinitionBuilder.http_upsert(http(), "Put", :fetch, "/c/{key}")
      assert_raise ArgumentError, ~r/must be an HTTP verb/, fn -> build(builder) end
    end

    test "a gRPC method that is not package.Service/Method" do
      builder = DefinitionBuilder.grpc_upsert(grpc(), "Put", "just-a-name", "id", :idempotent)
      assert_raise ArgumentError, ~r/must be 'package.Service\/Method'/, fn -> build(builder) end
    end

    test "a blank gRPC key field" do
      assert_raise ArgumentError, ~r/key field.*cannot be blank/, fn ->
        DefinitionBuilder.grpc_upsert(grpc(), "Put", "a.B/C", " ", :idempotent)
      end
    end

    test "a blank operation name" do
      assert_raise ArgumentError, ~r/operation name cannot be blank/, fn ->
        DefinitionBuilder.http_upsert(http(), "", :put, "/c/{key}")
      end
    end

    test "an unknown body" do
      assert_raise ArgumentError, ~r/:read_model, :empty, :patch or :merge_patch/, fn ->
        DefinitionBuilder.http_upsert(http(), "Put", :put, "/c/{key}", body: :json)
      end
    end
  end

  describe "inspecting a definition" do
    test "counts the operations and leaves out their headers" do
      definition =
        http()
        |> DefinitionBuilder.allow_writes()
        |> DefinitionBuilder.http_upsert("Put", :put, "/c/{key}",
          headers: %{"Authorization" => "secret"}
        )
        |> DefinitionBuilder.build("svc", "svc")

      text = inspect(definition)
      assert text =~ "operations: 1"
      refute text =~ "secret"
    end
  end

  defp build(builder), do: DefinitionBuilder.build(builder, "svc", "svc")
end
