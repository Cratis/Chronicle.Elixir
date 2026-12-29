# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.ExternalServices.DefinitionBuilder do
  @moduledoc """
  Immutable, pipe-friendly builder for external service definitions.

  Mirrors the C# client's `IExternalServiceBuilder`: `http/2` configures an
  HTTP endpoint, `grpc/2` a gRPC endpoint, `ms_sql/6` and `postgre_sql/6` configure a
  database endpoint (mutually exclusive with `http/2`, `grpc/2` and each other — the last
  call wins), and `with_basic_auth/3`, `with_bearer_token/2`, and `with_oauth/4` are
  likewise mutually exclusive with each other and only meaningful for HTTP and gRPC
  endpoints.
  """

  alias Cratis.Chronicle.ExternalServices.Definition

  defstruct type: :http,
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

  @http_verbs ~w(GET PUT POST PATCH DELETE)

  @type t :: %__MODULE__{
          type: :http | :grpc | :ms_sql | :postgre_sql,
          url: String.t(),
          authorization: Definition.authorization() | nil,
          headers: %{optional(String.t()) => String.t()},
          host: String.t(),
          port: non_neg_integer(),
          database: String.t(),
          username: String.t(),
          password: String.t(),
          options: %{optional(String.t()) => String.t()},
          grpc_descriptor_set: binary() | nil,
          allow_writes: boolean(),
          operations: %{optional(String.t()) => Definition.operation()}
        }

  @doc """
  Creates a new definition builder.
  """
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  Configures the service as an HTTP endpoint.
  """
  @spec http(t(), String.t()) :: t()
  def http(%__MODULE__{} = builder, url) when is_binary(url) do
    %{builder | type: :http, url: url}
  end

  @doc """
  Configures the service as a gRPC endpoint a capture can call a method on.

  By default the kernel reads the method's types from the server's gRPC reflection, so
  the server must have it enabled. A server without reflection is described by a
  descriptor set instead: see `with_grpc_descriptor_set/2`. Authorization and headers apply as for an HTTP endpoint,
  the headers being sent as call metadata. A capture on it names the method as its
  route: `api_source("Spectrum", route: "spectrum.Parameters/FindParametersStream", poll: "5m")`.
  """
  @spec grpc(t(), String.t()) :: t()
  def grpc(%__MODULE__{} = builder, url) when is_binary(url) do
    %{builder | type: :grpc, url: url}
  end

  @doc """
  Describes the messages of a gRPC endpoint with a protobuf descriptor set, so the kernel
  never asks the server for them and the server needs no gRPC reflection.

  `descriptor_set` is a serialized `google.protobuf.FileDescriptorSet` of the service and
  every file it imports, as `protoc --descriptor_set_out=spectrum.desc --include_imports
  spectrum.proto` writes it. What is registered is what the kernel reads with: it is a
  snapshot of the `.proto` the client has, so register it again when the service changes
  (a client does on every connection). Without it, or after `with_grpc_reflection/1`, the
  kernel uses the server's reflection. Building raises when the endpoint is not gRPC.
  """
  @spec with_grpc_descriptor_set(t(), binary()) :: t()
  def with_grpc_descriptor_set(%__MODULE__{} = builder, descriptor_set)
      when is_binary(descriptor_set) and byte_size(descriptor_set) > 0 do
    %{builder | grpc_descriptor_set: descriptor_set}
  end

  def with_grpc_descriptor_set(%__MODULE__{}, _descriptor_set) do
    raise ArgumentError, "a gRPC descriptor set is a non-empty binary"
  end

  @doc """
  Describes the messages of a gRPC endpoint with a descriptor set read from a file.

  Reads the file now, so a missing file fails here and not when the service is registered.
  See `with_grpc_descriptor_set/2`.
  """
  @spec with_grpc_descriptor_set_file(t(), Path.t()) :: t()
  def with_grpc_descriptor_set_file(%__MODULE__{} = builder, path) do
    with_grpc_descriptor_set(builder, File.read!(path))
  end

  @doc """
  Has the kernel ask the gRPC server for its messages through server reflection. That is
  the default; this undoes `with_grpc_descriptor_set/2`.
  """
  @spec with_grpc_reflection(t()) :: t()
  def with_grpc_reflection(%__MODULE__{} = builder), do: %{builder | grpc_descriptor_set: nil}

  @doc """
  Configures HTTP basic authentication.
  """
  @spec with_basic_auth(t(), String.t(), String.t()) :: t()
  def with_basic_auth(%__MODULE__{} = builder, username, password) do
    %{builder | authorization: {:basic, %{username: username, password: password}}}
  end

  @doc """
  Configures HTTP bearer-token authentication.
  """
  @spec with_bearer_token(t(), String.t()) :: t()
  def with_bearer_token(%__MODULE__{} = builder, token) do
    %{builder | authorization: {:bearer, %{token: token}}}
  end

  @doc """
  Configures OAuth client-credentials authentication. The optional `scope` is requested from
  the authority; when omitted no scope is sent.
  """
  @spec with_oauth(t(), String.t(), String.t(), String.t(), String.t() | nil) :: t()
  def with_oauth(%__MODULE__{} = builder, authority, client_id, client_secret, scope \\ nil) do
    oauth = %{authority: authority, client_id: client_id, client_secret: client_secret}
    oauth = if scope in [nil, ""], do: oauth, else: Map.put(oauth, :scope, scope)

    %{builder | authorization: {:oauth, oauth}}
  end

  @doc """
  Adds or replaces an HTTP header sent with every request.
  """
  @spec with_header(t(), String.t(), String.t()) :: t()
  def with_header(%__MODULE__{} = builder, key, value) do
    %{builder | headers: Map.put(builder.headers, key, value)}
  end

  @doc """
  Configures the service as a Microsoft SQL Server database endpoint.
  """
  @spec ms_sql(t(), String.t(), String.t(), String.t(), String.t(), non_neg_integer()) :: t()
  def ms_sql(%__MODULE__{} = builder, host, database, username, password, port \\ 0) do
    configure_database(builder, :ms_sql, host, database, username, password, port)
  end

  @doc """
  Configures the service as a PostgreSQL database endpoint.
  """
  @spec postgre_sql(t(), String.t(), String.t(), String.t(), String.t(), non_neg_integer()) ::
          t()
  def postgre_sql(%__MODULE__{} = builder, host, database, username, password, port \\ 0) do
    configure_database(builder, :postgre_sql, host, database, username, password, port)
  end

  @doc """
  Adds a provider-specific option to a database endpoint's connection configuration.
  """
  @spec with_option(t(), String.t(), String.t()) :: t()
  def with_option(%__MODULE__{} = builder, key, value) do
    %{builder | options: Map.put(builder.options, key, value)}
  end

  @doc """
  Allows Chronicle to write to the service. Without it the operations are registered but the
  kernel refuses to write: the permission is per service and off by default.
  """
  @spec allow_writes(t()) :: t()
  def allow_writes(%__MODULE__{} = builder), do: %{builder | allow_writes: true}

  @doc """
  Declares the HTTP operation that upserts an instance, named `name`.

  `method` is an HTTP verb (`:put`, `"POST"` ...) and `route` is relative to the service's
  address and holds `{key}`, or a placeholder such as `{group}` for a part of a composite key,
  where the instance goes, in the path or the query string. An HTTP operation needs an HTTP
  endpoint; building raises for any other.

  Options:

    * `:headers` — a map sent with the call.
    * `:body` — `:read_model` (default), `:empty` to send no body, `:patch` to send a JSON Patch
      (RFC 6902) of what differs between the state the service holds and the desired state, over
      the top level properties, or `:merge_patch` for a JSON Merge Patch (RFC 7386).
    * `:rename` — a map from a property name the service expects to the read model property sent
      under it.
    * `:omit` — a list of read model properties left out of the body, such as ones the service owns.
    * `:values` — a map of properties with a fixed value added to the body.
    * `:env_values` — a map from a property to the name of an environment variable of the Chronicle
      server its value is read from when the request is built, so a secret is neither stored in
      the registration nor recorded in an event.
    * `:response_path` — where in the response the instance is, or the list that holds it, as a dot
      separated path such as `"items"`.
    * `:response_match` — a map picking the instance out of that list: the item whose property
      equals the value, which is text or a placeholder such as `"{member}"` for a part of the key.
      When no item matches the instance is absent.
  """
  @spec http_upsert(t(), String.t(), atom() | String.t(), String.t(), keyword()) :: t()
  def http_upsert(builder, name, method, route, opts \\ []),
    do: add_http(builder, name, :upsert, method, route, opts)

  @doc "Declares the HTTP operation that removes an instance. See `http_upsert/5`."
  @spec http_remove(t(), String.t(), atom() | String.t(), String.t(), keyword()) :: t()
  def http_remove(builder, name, method, route, opts \\ []),
    do: add_http(builder, name, :remove, method, route, opts)

  @doc """
  Declares the HTTP operation that reads an instance back, so Chronicle can compare state and
  write only on a difference. See `http_upsert/5`.
  """
  @spec http_read(t(), String.t(), atom() | String.t(), String.t(), keyword()) :: t()
  def http_read(builder, name, method, route, opts \\ []),
    do: add_http(builder, name, :read, method, route, opts)

  @doc """
  Declares the unary gRPC method that upserts an instance, named `name`.

  `method` is `package.Service/Method`; `key_field` is the request field the key goes in;
  `body_field` is the request field the read model goes in (empty, the default: the read model is
  the request message). A gRPC operation needs a gRPC endpoint; building raises for any other.
  """
  @spec grpc_upsert(t(), String.t(), String.t(), String.t(), String.t()) :: t()
  def grpc_upsert(builder, name, method, key_field, body_field \\ ""),
    do: add_grpc(builder, name, :upsert, method, key_field, body_field)

  @doc "Declares the unary gRPC method that removes an instance. See `grpc_upsert/5`."
  @spec grpc_remove(t(), String.t(), String.t(), String.t()) :: t()
  def grpc_remove(builder, name, method, key_field),
    do: add_grpc(builder, name, :remove, method, key_field, "")

  @doc "Declares the unary gRPC method that reads an instance back. See `grpc_upsert/5`."
  @spec grpc_read(t(), String.t(), String.t(), String.t()) :: t()
  def grpc_read(builder, name, method, key_field),
    do: add_grpc(builder, name, :read, method, key_field, "")

  @doc """
  Builds an external service definition.
  """
  @spec build(t(), String.t(), String.t()) :: Definition.t()
  def build(%__MODULE__{} = builder, id, name) when is_binary(id) and is_binary(name) do
    if builder.grpc_descriptor_set != nil and builder.type != :grpc do
      raise ArgumentError,
            "the external service #{inspect(name)} has a gRPC descriptor set, but it is not a gRPC endpoint"
    end

    validate_operations!(builder, name)

    %Definition{
      id: id,
      name: name,
      type: builder.type,
      url: builder.url,
      authorization: builder.authorization,
      headers: builder.headers,
      host: builder.host,
      port: builder.port,
      database: builder.database,
      username: builder.username,
      password: builder.password,
      options: builder.options,
      grpc_descriptor_set: builder.grpc_descriptor_set,
      allow_writes: builder.allow_writes,
      operations: builder.operations
    }
  end

  defp add_http(%__MODULE__{} = builder, name, role, method, route, opts) do
    name = non_blank!(name, "an operation name")
    route = non_blank!(route, "the route of operation #{inspect(name)}")

    operation = %{
      kind: :http,
      role: role,
      method: method |> to_string() |> String.trim() |> String.upcase(),
      route: route,
      headers: opts |> Keyword.get(:headers, %{}) |> Map.new(),
      body: Keyword.get(opts, :body, :read_model),
      body_map: opts |> Keyword.get(:rename, %{}) |> stringify!(name, :rename),
      body_omit: opts |> Keyword.get(:omit, []) |> Enum.map(&to_string/1),
      body_values: build_values(name, opts),
      response_path: Keyword.get(opts, :response_path, ""),
      response_match:
        opts |> Keyword.get(:response_match, %{}) |> stringify!(name, :response_match)
    }

    unless operation.body in [:read_model, :empty, :patch, :merge_patch] do
      raise ArgumentError,
            "the body of operation #{inspect(name)} is :read_model, :empty, :patch or :merge_patch"
    end

    %{builder | operations: Map.put(builder.operations, name, operation)}
  end

  defp build_values(name, opts) do
    values = opts |> Keyword.get(:values, %{}) |> stringify!(name, :values)

    env_values =
      opts
      |> Keyword.get(:env_values, %{})
      |> stringify!(name, :env_values)
      |> Map.new(fn {property, variable} -> {property, "{env:#{variable}}"} end)

    Map.merge(values, env_values)
  end

  defp stringify!(map, _name, _option) when is_map(map) or is_list(map),
    do: Map.new(map, fn {key, value} -> {to_string(key), to_string(value)} end)

  defp stringify!(_other, name, option),
    do: raise(ArgumentError, "the #{inspect(option)} of operation #{inspect(name)} is a map")

  defp add_grpc(%__MODULE__{} = builder, name, role, method, key_field, body_field) do
    name = non_blank!(name, "an operation name")
    method = non_blank!(method, "the method of operation #{inspect(name)}")
    key_field = non_blank!(key_field, "the key field of operation #{inspect(name)}")

    operation = %{
      kind: :grpc,
      role: role,
      method: method,
      key_field: key_field,
      body_field: body_field || ""
    }

    %{builder | operations: Map.put(builder.operations, name, operation)}
  end

  defp non_blank!(value, what) when is_binary(value) do
    if String.trim(value) == "", do: raise(ArgumentError, "#{what} cannot be blank"), else: value
  end

  defp non_blank!(_value, what), do: raise(ArgumentError, "#{what} must be a string")

  defp validate_operations!(%__MODULE__{} = builder, service) do
    if builder.allow_writes and builder.type not in [:http, :grpc] do
      raise ArgumentError,
            "the external service #{inspect(service)} allows writes, but only an HTTP or gRPC external service can be written to"
    end

    for {name, op} <- builder.operations do
      validate_operation!(builder.type, service, name, op)
    end

    :ok
  end

  defp validate_operation!(:http, service, name, %{kind: :http} = op) do
    if op.method not in @http_verbs do
      raise ArgumentError,
            "the method of operation #{inspect(name)} of the external service #{inspect(service)} must be an HTTP verb (#{Enum.join(@http_verbs, ", ")})"
    end

    cond do
      not Regex.match?(~r/\{[A-Za-z_][A-Za-z0-9_.\-]*\}/, op.route) ->
        raise ArgumentError,
              "the route of operation #{inspect(name)} of the external service #{inspect(service)} must contain '{key}', or a placeholder such as '{group}' for a part of the key, where the instance goes"

      String.contains?(op.route, "://") or String.starts_with?(op.route, "//") ->
        raise ArgumentError,
              "the route of operation #{inspect(name)} of the external service #{inspect(service)} must be relative to the base address of the service"

      true ->
        :ok
    end
  end

  defp validate_operation!(:grpc, service, name, %{kind: :grpc} = op) do
    case String.split(op.method, "/") do
      [package_service, method] when package_service != "" and method != "" ->
        :ok

      _ ->
        raise ArgumentError,
              "the method of operation #{inspect(name)} of the external service #{inspect(service)} must be 'package.Service/Method'"
    end
  end

  defp validate_operation!(type, service, name, %{kind: kind}) do
    raise ArgumentError,
          "the external service #{inspect(service)} declares the #{kind} operation #{inspect(name)}, " <>
            "but it is #{endpoint_description(type)}"
  end

  defp endpoint_description(type) when type in [:http, :grpc], do: "a #{type} endpoint"
  defp endpoint_description(_type), do: "not an HTTP or gRPC endpoint"

  defp configure_database(%__MODULE__{} = builder, type, host, database, username, password, port) do
    %{
      builder
      | type: type,
        host: host,
        database: database,
        username: username,
        password: password,
        port: port
    }
  end
end
