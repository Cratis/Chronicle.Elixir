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
            grpc_descriptor_set: nil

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
          grpc_descriptor_set: binary() | nil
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
  Builds an external service definition.
  """
  @spec build(t(), String.t(), String.t()) :: Definition.t()
  def build(%__MODULE__{} = builder, id, name) when is_binary(id) and is_binary(name) do
    if builder.grpc_descriptor_set != nil and builder.type != :grpc do
      raise ArgumentError,
            "the external service #{inspect(name)} has a gRPC descriptor set, but it is not a gRPC endpoint"
    end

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
      grpc_descriptor_set: builder.grpc_descriptor_set
    }
  end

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
