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
          env_values: %{"password" => "MEMBER_PASSWORD"}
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

    test "renames, omits and adds values, naming the environment variable of a secret", %{
      operations: operations
    } do
      patch = operations["PatchMember"]
      assert patch."BodyMap" == %{"display_name" => "DisplayName"}
      assert patch."BodyOmit" == ["Id"]

      assert patch."BodyValues" == %{
               "source" => "chronicle",
               "password" => "{env:MEMBER_PASSWORD}"
             }
    end

    test "selects the instance from the response", %{operations: operations} do
      list = operations["ListMembers"]
      assert list."ResponsePath" == "items"
      assert list."ResponseMatch" == %{"id" => "{member}"}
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
