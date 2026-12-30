# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ExternalServiceShapingTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Contracts.ExternalServices.ExternalServiceEndpoint
  alias Cratis.Chronicle.ExternalServices.{Definition, DefinitionBuilder}

  defp http, do: DefinitionBuilder.http(DefinitionBuilder.new(), "https://groups.example.com")

  defp wire(builder) do
    endpoint =
      builder
      |> DefinitionBuilder.build("svc", "svc")
      |> Definition.to_proto()
      |> Map.fetch!(:Endpoint)

    endpoint |> ExternalServiceEndpoint.encode() |> ExternalServiceEndpoint.decode()
  end

  describe "an operation that shapes its request and selects the instance" do
    setup do
      builder =
        http()
        |> DefinitionBuilder.allow_writes()
        |> DefinitionBuilder.http_upsert(
          "PatchMember",
          :patch,
          "/groups/{group}/members/{member}",
          body: :patch,
          rename: %{"display_name" => "DisplayName"},
          omit: ["Id"],
          values: %{"source" => "chronicle"},
          secret_values: %{"password" => "member-password"},
          secret_headers: %{"X-Api-Key" => "customer-{group}-key"}
        )
        |> DefinitionBuilder.http_read("ListMembers", :get, "/groups/{group}/members",
          response_path: "items",
          response_match: %{"id" => "{member}"}
        )
        |> DefinitionBuilder.http_remove("MergeMember", :patch, "/m/{key}", body: :merge_patch)

      writes = builder |> wire() |> Map.fetch!(:Writes)
      {:ok, operations: Map.fetch!(writes, :Operations)}
    end

    test "sends a patch", %{operations: operations} do
      assert operations["PatchMember"]."Body" == :Patch
      assert operations["MergeMember"]."Body" == :MergePatch
    end

    test "renames, omits and adds values", %{
      operations: operations
    } do
      patch = operations["PatchMember"]
      assert patch."BodyMap" == %{"display_name" => "DisplayName"}
      assert patch."BodyOmit" == ["Id"]

      assert patch."BodyValues" == %{"source" => "chronicle"}
    end

    test "declares the stored secrets a header and a body property take", %{
      operations: operations
    } do
      patch = operations["PatchMember"]
      assert patch."BodySecrets" == %{"password" => "member-password"}
      assert patch."HeaderSecrets" == %{"X-Api-Key" => "customer-{group}-key"}
      assert operations["ListMembers"]."HeaderSecrets" == %{}
      assert operations["ListMembers"]."BodySecrets" == %{}
    end

    test "selects the instance from the response", %{operations: operations} do
      list = operations["ListMembers"]
      assert list."ResponsePath" == "items"
      assert list."ResponseMatch" == %{"id" => "{member}"}
    end
  end

  test "the removed :env_values option is refused and names what to use instead" do
    assert_raise ArgumentError, ~r/:env_values.*removed.*:secret_values/s, fn ->
      DefinitionBuilder.http_upsert(http(), "P", :put, "/c/{key}", env_values: %{"a" => "B"})
    end
  end

  test "a secret value needs a body to go in" do
    assert_raise ArgumentError, ~r/no body/, fn ->
      DefinitionBuilder.http_put_upsert(http(), "P", "/c/{key}",
        body: :empty,
        secret_values: %{"a" => "b"}
      )
    end
  end

  test "a route without any placeholder is refused" do
    assert_raise ArgumentError, ~r/must contain '\{key\}'/, fn ->
      http()
      |> DefinitionBuilder.allow_writes()
      |> DefinitionBuilder.http_upsert("P", :put, "/customers")
      |> DefinitionBuilder.build("svc", "svc")
    end
  end

  test "an unknown body kind is refused" do
    assert_raise ArgumentError, ~r/:read_model, :empty, :patch or :merge_patch/, fn ->
      DefinitionBuilder.http_upsert(http(), "P", :put, "/c/{key}", body: :weird)
    end
  end
end
