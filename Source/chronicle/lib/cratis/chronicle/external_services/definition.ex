# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ExternalServices.Definition do
  @moduledoc """
  Represents an external service definition registered with Chronicle.
  """

  alias Cratis.Chronicle.Contracts.ExternalServices.{
    BasicAuthorization,
    BearerTokenAuthorization,
    DatabaseEndpointConfiguration,
    ExternalServiceDefinition,
    ExternalServiceEndpoint,
    ExternalServiceOperation,
    ExternalServiceWrites,
    GrpcSchema,
    HttpEndpointConfiguration,
    ManagedIdentityAuthorization,
    OAuthAuthorization,
    OneOf_BasicAuthorization_BearerTokenAuthorization_OAuthAuthorization
  }

  defstruct id: "",
            name: "",
            type: :http,
            url: "",
            authorization: nil,
            headers: %{},
            host: "",
            port: 0,
            database: "",
            username: "",
            password: "",
            options: %{},
            grpc_descriptor_set: nil,
            allow_writes: false,
            operations: %{}

  @typedoc """
  A write operation of an external service, in the shape of its endpoint kind.

  An HTTP operation carries a `:method` (a verb), a `:route` holding `{key}`, `:headers` and
  `:body` (`:read_model` or `:empty`), and may declare `:header_secrets` and `:body_secrets`, maps from a header
  or a body property to the name of a stored secret. A write also carries `:idempotency`: `:idempotent`,
  `:not_idempotent`, or `nil` when it states nothing (an HTTP operation then follows its verb, a gRPC
  one is not idempotent). A gRPC operation carries a `:method`
  (`package.Service/Method`), a `:key_field` and a `:body_field` (empty: the read model is the
  request message).
  """
  @type operation ::
          %{
            kind: :http,
            role: :upsert | :remove | :read,
            method: String.t(),
            route: String.t(),
            headers: %{optional(String.t()) => String.t()},
            body: :read_model | :empty,
            idempotency: :idempotent | :not_idempotent | nil,
            header_secrets: %{optional(String.t()) => String.t()},
            body_secrets: %{optional(String.t()) => String.t()}
          }
          | %{
              kind: :grpc,
              role: :upsert | :remove | :read,
              method: String.t(),
              key_field: String.t(),
              body_field: String.t(),
              idempotency: :idempotent | :not_idempotent | nil
            }

  @type authorization ::
          {:basic, %{username: String.t(), password: String.t()}}
          | {:bearer, %{token: String.t()}}
          | {:oauth,
             %{
               required(:authority) => String.t(),
               required(:client_id) => String.t(),
               required(:client_secret) => String.t(),
               optional(:scope) => String.t()
             }}
          | {:managed_identity,
             %{required(:scope) => String.t(), required(:client_id) => String.t()}}

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          type: :http | :grpc | :ms_sql | :postgre_sql,
          url: String.t(),
          authorization: authorization() | nil,
          headers: %{optional(String.t()) => String.t()},
          host: String.t(),
          port: non_neg_integer(),
          database: String.t(),
          username: String.t(),
          password: String.t(),
          options: %{optional(String.t()) => String.t()},
          grpc_descriptor_set: binary() | nil,
          allow_writes: boolean(),
          operations: %{optional(String.t()) => operation()}
        }

  @doc false
  @spec to_proto(t()) :: ExternalServiceDefinition.t()
  def to_proto(%__MODULE__{} = definition) do
    struct(ExternalServiceDefinition,
      Id: definition.id,
      Name: definition.name,
      Endpoint: endpoint_to_proto(definition)
    )
  end

  # An HTTP and a gRPC endpoint share their configuration: a URL, an authorization and headers.
  defp endpoint_to_proto(%__MODULE__{type: type} = definition) when type in [:http, :grpc] do
    struct(ExternalServiceEndpoint,
      Type: if(type == :http, do: :Http, else: :Grpc),
      Http:
        struct(HttpEndpointConfiguration,
          Url: definition.url,
          Authorization: authorization_to_proto(definition.authorization),
          ManagedIdentity: managed_identity_to_proto(definition.authorization),
          Headers: definition.headers
        ),
      Schema: schema_to_proto(definition),
      Writes: writes_to_proto(definition)
    )
  end

  defp endpoint_to_proto(%__MODULE__{type: type} = definition) do
    struct(ExternalServiceEndpoint,
      Type: database_type_to_proto(type),
      Database:
        struct(DatabaseEndpointConfiguration,
          Host: definition.host,
          Port: definition.port,
          Database: definition.database,
          Username: definition.username,
          Password: definition.password,
          Options: definition.options
        )
    )
  end

  # No write part at all is what a service that is only read has always meant to the kernel.
  defp writes_to_proto(%__MODULE__{allow_writes: false, operations: operations})
       when map_size(operations) == 0,
       do: nil

  defp writes_to_proto(%__MODULE__{} = definition) do
    struct(ExternalServiceWrites,
      AllowWrites: definition.allow_writes,
      Operations:
        Map.new(definition.operations, fn {name, op} -> {name, operation_to_proto(op)} end)
    )
  end

  defp operation_to_proto(%{kind: :http} = op) do
    struct(ExternalServiceOperation,
      Role: role_to_proto(op.role),
      Method: op.method,
      Route: op.route,
      Headers: op.headers,
      Body: body_to_proto(op.body),
      BodyMap: Map.get(op, :body_map, %{}),
      BodyOmit: Map.get(op, :body_omit, []),
      BodyValues: Map.get(op, :body_values, %{}),
      ResponsePath: Map.get(op, :response_path, ""),
      ResponseMatch: Map.get(op, :response_match, %{}),
      HeaderSecrets: Map.get(op, :header_secrets, %{}),
      BodySecrets: Map.get(op, :body_secrets, %{}),
      Idempotency: idempotency_to_proto(Map.get(op, :idempotency))
    )
  end

  defp operation_to_proto(%{kind: :grpc} = op) do
    struct(ExternalServiceOperation,
      Role: role_to_proto(op.role),
      Method: op.method,
      KeyField: op.key_field,
      BodyField: op.body_field,
      Idempotency: idempotency_to_proto(Map.get(op, :idempotency))
    )
  end

  defp body_to_proto(:empty), do: :Empty
  defp body_to_proto(:patch), do: :Patch
  defp body_to_proto(:merge_patch), do: :MergePatch
  defp body_to_proto(_read_model), do: :ReadModel

  # Unspecified is what an operation that states nothing has always been to the kernel: an HTTP one follows its
  # verb, a gRPC one is not idempotent.
  defp idempotency_to_proto(:idempotent), do: :Idempotent
  defp idempotency_to_proto(:not_idempotent), do: :NotIdempotent
  defp idempotency_to_proto(nil), do: :Unspecified

  defp role_to_proto(:upsert), do: :Upsert
  defp role_to_proto(:remove), do: :Remove
  defp role_to_proto(:read), do: :Read

  # Unset is reflection, which is what a definition without a schema has always meant to the kernel.
  defp schema_to_proto(%__MODULE__{type: :grpc, grpc_descriptor_set: descriptor_set})
       when is_binary(descriptor_set) and byte_size(descriptor_set) > 0 do
    struct(GrpcSchema, Source: :Descriptor, FileDescriptorSet: descriptor_set)
  end

  defp schema_to_proto(%__MODULE__{}), do: nil

  defp database_type_to_proto(:ms_sql), do: :MsSql
  defp database_type_to_proto(:postgre_sql), do: :PostgreSql

  defp authorization_to_proto(nil), do: nil

  # Managed identity travels beside the credential oneof, not in it.
  defp authorization_to_proto({:managed_identity, _identity}), do: nil

  defp authorization_to_proto({:basic, %{username: username, password: password}}) do
    struct(OneOf_BasicAuthorization_BearerTokenAuthorization_OAuthAuthorization,
      Value0: struct(BasicAuthorization, Username: username, Password: password)
    )
  end

  defp authorization_to_proto({:bearer, %{token: token}}) do
    struct(OneOf_BasicAuthorization_BearerTokenAuthorization_OAuthAuthorization,
      Value1: struct(BearerTokenAuthorization, Token: token)
    )
  end

  defp authorization_to_proto(
         {:oauth,
          %{authority: authority, client_id: client_id, client_secret: client_secret} = oauth}
       ) do
    struct(OneOf_BasicAuthorization_BearerTokenAuthorization_OAuthAuthorization,
      Value2:
        struct(OAuthAuthorization,
          Authority: authority,
          ClientId: client_id,
          ClientSecret: client_secret,
          Scope: Map.get(oauth, :scope) || ""
        )
    )
  end

  # An unexpected shape is refused without echoing it: the value may hold a credential.
  defp authorization_to_proto(_authorization), do: raise_unsupported_authorization()

  defp managed_identity_to_proto({:managed_identity, %{scope: scope} = identity}) do
    struct(ManagedIdentityAuthorization,
      ClientId: Map.get(identity, :client_id) || "",
      Scope: scope
    )
  end

  defp managed_identity_to_proto(_authorization), do: nil

  defp raise_unsupported_authorization do
    raise ArgumentError,
          "unsupported external service authorization; use DefinitionBuilder.with_basic_auth/3, " <>
            "with_bearer_token/2, with_oauth/5 or with_managed_identity/3"
  end
end

defimpl Inspect, for: Cratis.Chronicle.ExternalServices.Definition do
  # Definitions end up in crash reports, logger metadata and process state dumps, so inspecting one never shows a
  # credential. Credentials, user names, the URL's user info, path and query, and header and option names and
  # values are left out: a URL shows only its origin, headers and options only how many there are. Anything that
  # does not have the expected shape is shown as :redacted. Inspecting with `structs: false` or Erlang's own
  # formatting bypasses this protocol and prints the raw fields; never log a definition that way.
  import Inspect.Algebra

  @authorization_kinds [:basic, :bearer, :oauth, :managed_identity]
  @host ~r/\A(?:[A-Za-z0-9](?:[A-Za-z0-9.\-]*[A-Za-z0-9])?|\[[0-9A-Fa-f:.]+\])\z/

  def inspect(definition, opts) do
    fields = [
      id: definition.id,
      name: definition.name,
      type: definition.type,
      url: origin(definition.url),
      authorization: redact_authorization(definition.authorization),
      headers: count(definition.headers),
      host: host(definition.host),
      port: port(definition.port),
      database: text(definition.database),
      username: redact(definition.username),
      password: redact(definition.password),
      options: count(definition.options),
      grpc_descriptor_set: size(definition.grpc_descriptor_set),
      allow_writes: definition.allow_writes,
      operations: count(definition.operations)
    ]

    container_doc(
      "#Cratis.Chronicle.ExternalServices.Definition<",
      fields,
      ">",
      opts,
      fn {key, value}, opts -> concat([Atom.to_string(key), ": ", to_doc(value, opts)]) end,
      separator: ",",
      break: :strict
    )
  end

  defp redact_authorization(nil), do: nil

  defp redact_authorization({kind, _credentials}) when kind in @authorization_kinds,
    do: {kind, :redacted}

  defp redact_authorization(_other), do: :redacted

  defp redact(value) when value in ["", nil], do: value
  defp redact(_value), do: :redacted

  defp count(map) when is_map(map), do: map_size(map)
  defp count(_other), do: :redacted

  # A descriptor set describes a service and holds no secret, but it is large: show how large.
  defp size(nil), do: nil
  defp size(set) when is_binary(set), do: "#{byte_size(set)} bytes"
  defp size(_other), do: :redacted

  defp port(port) when is_integer(port), do: port
  defp port(_other), do: :redacted

  defp text(value) when is_binary(value) or is_nil(value), do: value
  defp text(_other), do: :redacted

  defp host(""), do: ""

  defp host(host) when is_binary(host),
    do: if(Regex.match?(@host, host), do: host, else: :redacted)

  defp host(_other), do: :redacted

  defp origin(""), do: ""

  defp origin(url) when is_binary(url) do
    with %URI{scheme: scheme, host: host, port: port} when is_binary(scheme) and is_binary(host) <-
           URI.parse(url),
         true <- Regex.match?(~r/\A[A-Za-z][A-Za-z0-9+.\-]*\z/, scheme),
         true <- Regex.match?(@host, host) do
      default_port = URI.default_port(scheme)
      suffix = if is_integer(port) and port != default_port, do: ":#{port}", else: ""
      "#{scheme}://#{host}#{suffix}"
    else
      _ -> :redacted
    end
  rescue
    _ -> :redacted
  end

  defp origin(_other), do: :redacted
end
