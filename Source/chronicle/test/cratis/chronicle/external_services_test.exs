# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ExternalServicesTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.ExternalServices.{Definition, DefinitionBuilder}

  describe "register_all/3" do
    test "has nothing to send when no service is declared" do
      assert Cratis.Chronicle.ExternalServices.register_all(nil, "store", []) == :ok
    end
  end

  describe "DefinitionBuilder" do
    test "http/2 configures an HTTP endpoint" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.http("https://example.com")
        |> DefinitionBuilder.build("svc", "svc")

      assert definition.id == "svc"
      assert definition.name == "svc"
      assert definition.type == :http
      assert definition.url == "https://example.com"
      assert definition.authorization == nil
    end

    test "grpc/2 configures a gRPC endpoint with the authorization and headers of an HTTP one" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://spectrum.example.com")
        |> DefinitionBuilder.with_bearer_token("token")
        |> DefinitionBuilder.with_header("x-tenant", "acme")
        |> DefinitionBuilder.build("spectrum", "spectrum")

      assert definition.type == :grpc
      assert definition.url == "https://spectrum.example.com"
      assert definition.authorization == {:bearer, %{token: "token"}}
      assert definition.headers == %{"x-tenant" => "acme"}
    end

    test "grpc/2 after http/2 wins, and the other way around" do
      grpc_last =
        DefinitionBuilder.new()
        |> DefinitionBuilder.http("https://a.example.com")
        |> DefinitionBuilder.grpc("https://b.example.com")
        |> DefinitionBuilder.build("svc", "svc")

      http_last =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://b.example.com")
        |> DefinitionBuilder.http("https://a.example.com")
        |> DefinitionBuilder.build("svc", "svc")

      assert {grpc_last.type, grpc_last.url} == {:grpc, "https://b.example.com"}
      assert {http_last.type, http_last.url} == {:http, "https://a.example.com"}
    end

    test "auth methods are mutually exclusive, last call wins" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.http("https://example.com")
        |> DefinitionBuilder.with_basic_auth("user", "pass")
        |> DefinitionBuilder.with_bearer_token("token")
        |> DefinitionBuilder.with_oauth("https://authority", "client-id", "client-secret")
        |> DefinitionBuilder.build("svc", "svc")

      assert definition.authorization ==
               {:oauth,
                %{
                  authority: "https://authority",
                  client_id: "client-id",
                  client_secret: "client-secret"
                }}
    end

    test "with_header/3 accumulates headers, last write wins per key" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.http("https://example.com")
        |> DefinitionBuilder.with_header("x-a", "1")
        |> DefinitionBuilder.with_header("x-b", "2")
        |> DefinitionBuilder.with_header("x-a", "3")
        |> DefinitionBuilder.build("svc", "svc")

      assert definition.headers == %{"x-a" => "3", "x-b" => "2"}
    end

    test "ms_sql/6 configures a database endpoint, mutually exclusive with http" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.http("https://example.com")
        |> DefinitionBuilder.ms_sql("db-host", "my-db", "user", "pass", 1433)
        |> DefinitionBuilder.build("svc", "svc")

      assert definition.type == :ms_sql
      assert definition.host == "db-host"
      assert definition.database == "my-db"
      assert definition.username == "user"
      assert definition.password == "pass"
      assert definition.port == 1433
    end

    test "postgre_sql/6 defaults port to 0" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.postgre_sql("db-host", "my-db", "user", "pass")
        |> DefinitionBuilder.build("svc", "svc")

      assert definition.type == :postgre_sql
      assert definition.port == 0
    end

    test "postgre_sql/6 after ms_sql/6 wins, mutually exclusive" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.ms_sql("mssql-host", "mssql-db", "u1", "p1", 1433)
        |> DefinitionBuilder.postgre_sql("pg-host", "pg-db", "u2", "p2", 5432)
        |> DefinitionBuilder.build("svc", "svc")

      assert definition.type == :postgre_sql
      assert definition.host == "pg-host"
      assert definition.database == "pg-db"
    end

    test "with_option/3 accumulates provider-specific connection options" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.ms_sql("db-host", "my-db", "user", "pass")
        |> DefinitionBuilder.with_option("Encrypt", "true")
        |> DefinitionBuilder.with_option("TrustServerCertificate", "true")
        |> DefinitionBuilder.build("svc", "svc")

      assert definition.options == %{"Encrypt" => "true", "TrustServerCertificate" => "true"}
    end
  end

  describe "Definition.to_proto/1 OAuth scope" do
    defp oauth_proto(scope_args) do
      DefinitionBuilder.new()
      |> DefinitionBuilder.http("https://example.com")
      |> then(
        &apply(DefinitionBuilder, :with_oauth, [&1, "https://auth", "id", "secret" | scope_args])
      )
      |> DefinitionBuilder.build("svc", "svc")
      |> Definition.to_proto()
      |> Map.get(:Endpoint)
      |> Map.get(:Http)
      |> Map.get(:Authorization)
      |> Map.get(:Value2)
    end

    test "forwards the scope when given" do
      assert Map.get(oauth_proto(["read write"]), :Scope) == "read write"
    end

    test "leaves the scope empty when omitted" do
      assert Map.get(oauth_proto([]), :Scope) == ""
    end
  end

  describe "managed identity" do
    defp managed_identity_endpoint(configure) do
      DefinitionBuilder.new()
      |> DefinitionBuilder.http("https://example.com")
      |> configure.()
      |> DefinitionBuilder.build("svc", "svc")
      |> Definition.to_proto()
      |> Map.get(:Endpoint)
      |> Map.get(:Http)
    end

    test "sends the scope, with no client id for the system-assigned identity" do
      http =
        managed_identity_endpoint(
          &DefinitionBuilder.with_managed_identity(&1, "api://orders/.default")
        )

      assert %{Scope: "api://orders/.default", ClientId: ""} = http."ManagedIdentity"
      assert http."Authorization" == nil
    end

    test "sends the client id of a user-assigned identity" do
      http =
        managed_identity_endpoint(
          &DefinitionBuilder.with_managed_identity(&1, "api://billing/.default", "client-1")
        )

      assert %{Scope: "api://billing/.default", ClientId: "client-1"} = http."ManagedIdentity"
    end

    test "replaces another authorization and is replaced by one, last call wins" do
      with_bearer =
        managed_identity_endpoint(fn builder ->
          builder
          |> DefinitionBuilder.with_bearer_token("token")
          |> DefinitionBuilder.with_managed_identity("scope")
        end)

      assert with_bearer."ManagedIdentity"."Scope" == "scope"
      assert with_bearer."Authorization" == nil

      bearer_last =
        managed_identity_endpoint(fn builder ->
          builder
          |> DefinitionBuilder.with_managed_identity("scope")
          |> DefinitionBuilder.with_bearer_token("token")
        end)

      assert bearer_last."ManagedIdentity" == nil
      assert bearer_last."Authorization"."Value1"."Token" == "token"
    end

    test "a blank scope is refused" do
      assert_raise ArgumentError, ~r/scope/, fn ->
        DefinitionBuilder.with_managed_identity(DefinitionBuilder.new(), " ")
      end
    end

    test "a gRPC service takes it too" do
      http =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://example.com")
        |> DefinitionBuilder.with_managed_identity("scope")
        |> DefinitionBuilder.build("svc", "svc")
        |> Definition.to_proto()
        |> then(& &1."Endpoint"."Http")

      assert http."ManagedIdentity"."Scope" == "scope"
    end
  end

  describe "Definition.to_proto/1" do
    test "converts an HTTP definition with bearer auth" do
      proto =
        DefinitionBuilder.new()
        |> DefinitionBuilder.http("https://example.com")
        |> DefinitionBuilder.with_bearer_token("token")
        |> DefinitionBuilder.with_header("x-source", "chronicle-elixir")
        |> DefinitionBuilder.build("svc", "svc")
        |> Definition.to_proto()

      assert Map.get(proto, :Id) == "svc"
      assert Map.get(proto, :Name) == "svc"
      endpoint = Map.get(proto, :Endpoint)
      assert Map.get(endpoint, :Type) == :Http
      http = Map.get(endpoint, :Http)
      assert Map.get(http, :Url) == "https://example.com"
      assert Map.get(http, :Headers) == %{"x-source" => "chronicle-elixir"}
      authorization = Map.get(http, :Authorization)
      assert Map.get(Map.get(authorization, :Value1), :Token) == "token"
      assert Map.get(endpoint, :Database) == nil
    end

    test "converts a gRPC definition to the Grpc endpoint type with an HTTP configuration" do
      proto =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://spectrum.example.com")
        |> DefinitionBuilder.with_bearer_token("token")
        |> DefinitionBuilder.build("spectrum", "spectrum")
        |> Definition.to_proto()

      endpoint = Map.get(proto, :Endpoint)
      assert Map.get(endpoint, :Type) == :Grpc
      assert Map.get(Map.get(endpoint, :Http), :Url) == "https://spectrum.example.com"
      assert Map.get(endpoint, :Database) == nil
    end

    test "a gRPC definition without a descriptor set sends no schema, so the kernel uses reflection" do
      proto =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://spectrum.example.com")
        |> DefinitionBuilder.build("spectrum", "spectrum")
        |> Definition.to_proto()

      assert proto |> Map.get(:Endpoint) |> Map.get(:Schema) == nil
    end

    test "a gRPC definition with a descriptor set sends it as the schema" do
      proto =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://spectrum.example.com")
        |> DefinitionBuilder.with_grpc_descriptor_set(<<10, 20, 30>>)
        |> DefinitionBuilder.build("spectrum", "spectrum")
        |> Definition.to_proto()

      schema = proto |> Map.get(:Endpoint) |> Map.get(:Schema)
      assert Map.get(schema, :Source) == :Descriptor
      assert Map.get(schema, :FileDescriptorSet) == <<10, 20, 30>>
    end

    test "with_grpc_reflection/1 goes back to the default after a descriptor set" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://spectrum.example.com")
        |> DefinitionBuilder.with_grpc_descriptor_set(<<1>>)
        |> DefinitionBuilder.with_grpc_reflection()
        |> DefinitionBuilder.build("spectrum", "spectrum")

      assert definition.grpc_descriptor_set == nil
      assert definition |> Definition.to_proto() |> Map.get(:Endpoint) |> Map.get(:Schema) == nil
    end

    test "with_grpc_descriptor_set_file/2 reads the file" do
      path = Path.join(System.tmp_dir!(), "spectrum-#{System.unique_integer([:positive])}.desc")
      File.write!(path, <<7, 8, 9>>)
      on_exit(fn -> File.rm(path) end)

      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://spectrum.example.com")
        |> DefinitionBuilder.with_grpc_descriptor_set_file(path)
        |> DefinitionBuilder.build("spectrum", "spectrum")

      assert definition.grpc_descriptor_set == <<7, 8, 9>>
    end

    test "an empty descriptor set is refused" do
      assert_raise ArgumentError, fn ->
        DefinitionBuilder.with_grpc_descriptor_set(DefinitionBuilder.new(), <<>>)
      end
    end

    test "a descriptor set on an endpoint that is not gRPC is refused when building" do
      error =
        assert_raise ArgumentError, fn ->
          DefinitionBuilder.new()
          |> DefinitionBuilder.http("https://api.example.com")
          |> DefinitionBuilder.with_grpc_descriptor_set(<<1, 2>>)
          |> DefinitionBuilder.build("api", "Api")
        end

      assert error.message =~ "\"Api\""
    end

    test "inspecting a definition shows the size of the descriptor set and not its bytes" do
      definition =
        DefinitionBuilder.new()
        |> DefinitionBuilder.grpc("https://spectrum.example.com")
        |> DefinitionBuilder.with_grpc_descriptor_set(<<1, 2, 3, 4>>)
        |> DefinitionBuilder.build("spectrum", "spectrum")

      assert inspect(definition) =~ "grpc_descriptor_set: \"4 bytes\""
    end

    test "converts a database definition" do
      proto =
        DefinitionBuilder.new()
        |> DefinitionBuilder.postgre_sql("db-host", "my-db", "user", "pass", 5432)
        |> DefinitionBuilder.with_option("sslmode", "require")
        |> DefinitionBuilder.build("svc", "svc")
        |> Definition.to_proto()

      endpoint = Map.get(proto, :Endpoint)
      assert Map.get(endpoint, :Type) == :PostgreSql
      assert Map.get(endpoint, :Http) == nil
      database = Map.get(endpoint, :Database)
      assert Map.get(database, :Host) == "db-host"
      assert Map.get(database, :Database) == "my-db"
      assert Map.get(database, :Options) == %{"sslmode" => "require"}
    end
  end

  describe "inspecting a definition" do
    @credential "credential-that-must-not-leak"

    defp with_http(url \\ "https://example.com"),
      do: DefinitionBuilder.new() |> DefinitionBuilder.http(url)

    defp definitions do
      credential = @credential

      [
        basic: with_http() |> DefinitionBuilder.with_basic_auth("user", credential),
        bearer:
          DefinitionBuilder.new()
          |> DefinitionBuilder.grpc("https://example.com")
          |> DefinitionBuilder.with_bearer_token(credential),
        oauth:
          with_http()
          |> DefinitionBuilder.with_oauth("https://auth.example.com", "client", credential),
        header_value: with_http() |> DefinitionBuilder.with_header("x-api-key", credential),
        header_name: with_http() |> DefinitionBuilder.with_header(credential, "value"),
        url_user_info: with_http("https://user:#{credential}@example.com/hook"),
        url_user_info_without_host: with_http("https://user:#{credential}@/"),
        url_path_and_query:
          with_http("https://example.com/hooks/#{credential}?key=#{credential}"),
        url_without_authority: with_http(credential),
        database_password:
          DefinitionBuilder.postgre_sql(
            DefinitionBuilder.new(),
            "db.example.com",
            "store",
            "user",
            credential
          ),
        database_username:
          DefinitionBuilder.postgre_sql(
            DefinitionBuilder.new(),
            "db.example.com",
            "store",
            credential,
            "secret"
          ),
        option:
          DefinitionBuilder.ms_sql(
            DefinitionBuilder.new(),
            "db.example.com",
            "store",
            "user",
            "secret"
          )
          |> DefinitionBuilder.with_option(credential, credential)
      ]
      |> Enum.map(fn {kind, builder} ->
        {kind, DefinitionBuilder.build(builder, "svc-id", "Service name")}
      end)
      |> Kernel.++(
        unknown_authorization_kind: %Definition{
          id: "svc-id",
          name: "Service name",
          authorization: {String.to_atom(credential), %{}}
        },
        unexpected_authorization_shape: %Definition{
          id: "svc-id",
          name: "Service name",
          authorization: %{token: credential}
        },
        unexpected_host: %Definition{
          id: "svc-id",
          name: "Service name",
          type: :ms_sql,
          host: credential <> "@x"
        }
      )
    end

    for mode <- [[], [pretty: true, limit: :infinity], [limit: 3]] do
      test "shows no credential with #{inspect(mode)}" do
        for {kind, definition} <- definitions() do
          output = inspect(definition, unquote(mode))

          refute output =~ @credential, "#{kind} leaked: #{output}"
          assert output =~ "svc-id", "#{kind} lost its id"
        end
      end
    end

    test "shows the service and the origin of its URL" do
      output =
        inspect(
          with_http("https://example.com:8443/hooks/x")
          |> DefinitionBuilder.build("svc-id", "Service name")
        )

      assert output =~ "Service name"
      assert output =~ ~s(url: "https://example.com:8443")
    end

    test "registering a definition with an unexpected authorization refuses it without echoing it" do
      definition = %Definition{
        id: "svc-id",
        name: "Service name",
        authorization: %{token: @credential}
      }

      error = assert_raise ArgumentError, fn -> Definition.to_proto(definition) end

      refute Exception.message(error) =~ @credential
      refute inspect(error) =~ @credential
    end
  end
end
