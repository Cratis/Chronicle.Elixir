# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ExternalServiceIdempotencyTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Cratis.Chronicle.Contracts.ExternalServices.ExternalServiceEndpoint
  alias Cratis.Chronicle.ExternalServices.{Definition, DefinitionBuilder}

  defp http, do: DefinitionBuilder.http(DefinitionBuilder.new(), "https://orders.example.com")
  defp grpc, do: DefinitionBuilder.grpc(DefinitionBuilder.new(), "https://orders.example.com")

  # The operations as the kernel receives them: through the wire.
  defp operations(builder) do
    endpoint =
      builder
      |> DefinitionBuilder.allow_writes()
      |> DefinitionBuilder.build("svc", "svc")
      |> Definition.to_proto()
      |> Map.fetch!(:Endpoint)

    endpoint
    |> ExternalServiceEndpoint.encode()
    |> ExternalServiceEndpoint.decode()
    |> Map.fetch!(:Writes)
    |> Map.fetch!(:Operations)
  end

  defp idempotency(builder, name), do: operations(builder)[name]."Idempotency"

  describe "the typed HTTP declarations" do
    test "state the verb, the role and nothing about idempotency, so the verb decides" do
      ops =
        http()
        |> DefinitionBuilder.http_put_upsert("Put", "/o/{key}")
        |> DefinitionBuilder.http_post_upsert("Post", "/o/{key}")
        |> DefinitionBuilder.http_patch_upsert("Patch", "/o/{key}")
        |> DefinitionBuilder.http_delete_remove("Delete", "/o/{key}")
        |> DefinitionBuilder.http_post_remove("PostRemove", "/o/{key}")
        |> DefinitionBuilder.http_get_read("Get", "/o/{key}")
        |> DefinitionBuilder.http_post_read("PostRead", "/o/{key}")
        |> operations()

      shape = fn name -> {ops[name]."Role", ops[name]."Method", ops[name]."Idempotency"} end

      assert shape.("Put") == {:Upsert, "PUT", :Unspecified}
      assert shape.("Post") == {:Upsert, "POST", :Unspecified}
      assert shape.("Patch") == {:Upsert, "PATCH", :Unspecified}
      assert shape.("Delete") == {:Remove, "DELETE", :Unspecified}
      assert shape.("PostRemove") == {:Remove, "POST", :Unspecified}
      assert shape.("Get") == {:Read, "GET", :Unspecified}
      assert shape.("PostRead") == {:Read, "POST", :Unspecified}
    end

    test "state idempotent over a verb that is not" do
      builder =
        DefinitionBuilder.http_post_upsert(http(), "Create", "/o/{key}", idempotency: :idempotent)

      assert idempotency(builder, "Create") == :Idempotent
    end

    test "state not idempotent over a verb that is" do
      builder =
        DefinitionBuilder.http_delete_remove(http(), "Cancel", "/o/{key}",
          idempotency: :not_idempotent
        )

      assert idempotency(builder, "Cancel") == :NotIdempotent
    end

    test "the generic declarations take the same option" do
      builder =
        DefinitionBuilder.http_upsert(http(), "Patch", :patch, "/o/{key}",
          idempotency: :idempotent
        )

      assert idempotency(builder, "Patch") == :Idempotent
    end

    test "refuse an idempotency that is neither idempotent nor not idempotent" do
      assert_raise ArgumentError, ~r/"Create".*:idempotent or :not_idempotent.*:sometimes/, fn ->
        DefinitionBuilder.http_post_upsert(http(), "Create", "/o/{key}", idempotency: :sometimes)
      end
    end

    test "refuse an idempotency on a read, which is always safe to repeat" do
      assert_raise ArgumentError, ~r/"Get" is a read.*takes no :idempotency/, fn ->
        DefinitionBuilder.http_get_read(http(), "Get", "/o/{key}", idempotency: :idempotent)
      end
    end

    test "keep the other options working beside the idempotency" do
      builder =
        DefinitionBuilder.http_patch_upsert(http(), "Patch", "/o/{key}",
          body: :patch,
          idempotency: :idempotent
        )

      op = operations(builder)["Patch"]
      assert {op."Body", op."Idempotency"} == {:Patch, :Idempotent}
    end
  end

  describe "gRPC writes" do
    test "carry the idempotency that is stated" do
      builder =
        grpc()
        |> DefinitionBuilder.grpc_upsert("Put", "o.Orders/Put", "id", :idempotent, "order")
        |> DefinitionBuilder.grpc_remove("Delete", "o.Orders/Delete", "id", :not_idempotent)
        |> DefinitionBuilder.grpc_read("Get", "o.Orders/Get", "id")

      ops = operations(builder)

      assert {ops["Put"]."Idempotency", ops["Put"]."BodyField"} == {:Idempotent, "order"}
      assert ops["Delete"]."Idempotency" == :NotIdempotent
      assert ops["Get"]."Idempotency" == :Unspecified
    end

    test "refuse an upsert that does not state it as :idempotent or :not_idempotent" do
      assert_raise ArgumentError, ~r/"Put".*:idempotent or :not_idempotent.*nil/, fn ->
        DefinitionBuilder.grpc_upsert(grpc(), "Put", "o.Orders/Put", "id", nil)
      end
    end

    test "refuse a remove that does not state it as :idempotent or :not_idempotent" do
      assert_raise ArgumentError, ~r/"Delete".*:idempotent or :not_idempotent/, fn ->
        DefinitionBuilder.grpc_remove(grpc(), "Delete", "o.Orders/Delete", "id", :maybe)
      end
    end

    # The older forms stay for what is already written against them; the wire sees an unstated
    # idempotency, which the kernel resolves to not idempotent for gRPC.
    @tag :deprecated
    test "the older forms without it still build and send an unstated idempotency" do
      builder =
        Code.eval_string(
          """
          import Cratis.Chronicle.ExternalServices.DefinitionBuilder
          grpc = grpc(new(), "https://orders.example.com")
          grpc |> grpc_upsert("Put", "o.Orders/Put", "id") |> grpc_remove("Delete", "o.Orders/Delete", "id")
          """,
          [],
          __ENV__
        )
        |> elem(0)

      ops = operations(builder)

      assert {ops["Put"]."Idempotency", ops["Delete"]."Idempotency"} ==
               {:Unspecified, :Unspecified}
    end

    test "the older body field form warns and sends an unstated idempotency" do
      warning =
        capture_io(:stderr, fn ->
          builder =
            Code.eval_string(
              ~s|Cratis.Chronicle.ExternalServices.DefinitionBuilder.grpc_upsert(Cratis.Chronicle.ExternalServices.DefinitionBuilder.grpc(Cratis.Chronicle.ExternalServices.DefinitionBuilder.new(), "https://o.example.com"), "Put", "o.Orders/Put", "id", "order")|
            )
            |> elem(0)

          send(self(), {:builder, builder})
        end)

      assert warning =~ "deprecated"
      assert_received {:builder, builder}
      op = operations(builder)["Put"]
      assert {op."Idempotency", op."BodyField"} == {:Unspecified, "order"}
    end
  end

  describe "a definition without an idempotency anywhere" do
    test "sends every operation as unspecified, as before" do
      ops =
        http()
        |> DefinitionBuilder.http_upsert("Put", :put, "/o/{key}")
        |> operations()

      assert ops["Put"]."Idempotency" == :Unspecified
    end
  end
end
