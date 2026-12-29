# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Sinks.WellKnownSinkTypes do
  @moduledoc """
  Well-known sink type identifiers for Chronicle projections and reducers.

  Use these atoms as the `:default_sink_type_id` option when starting
  `Cratis.Chronicle.Client`. The default is `:mongodb`.

  ## Available types

    * `:mongodb` — persists read models into MongoDB (default)
    * `:sql` — persists read models into a SQL database
    * `:in_memory` — persists read models in memory only
    * `:none` — no sink configured (used by passive projections)
    * `:neo4j` — stores graph projections in Neo4j (the default for graphs, see
      `Cratis.Chronicle.Graphs.Graph`)
    * `:in_memory_graph` — stores graph projections in the kernel's memory, for development
      and tests

  The `"ExternalService"` sink (`external_service/0`) is declared per read model rather than as a
  default; see `Cratis.Chronicle.Sinks.ExternalServiceSink`.

  ## Example

      {Cratis.Chronicle.Client,
        connection_string: "chronicle://localhost:35000",
        event_store: "my-store",
        default_sink_type_id: :sql,
        read_models: [MyApp.ReadModels.Account]}
  """

  @mongodb "MongoDB"
  @sql "SQL"
  @in_memory "InMemory"
  @none "None"
  @neo4j "Neo4j"
  @in_memory_graph "InMemoryGraph"
  @external_service "ExternalService"

  @doc "Sink type identifier for MongoDB."
  @spec mongodb() :: String.t()
  def mongodb, do: @mongodb

  @doc "Sink type identifier for SQL."
  @spec sql() :: String.t()
  def sql, do: @sql

  @doc "Sink type identifier for InMemory."
  @spec in_memory() :: String.t()
  def in_memory, do: @in_memory

  @doc "Sink type identifier for None (no sink)."
  @spec none() :: String.t()
  def none, do: @none

  @doc "Sink type identifier for Neo4j, the default graph sink."
  @spec neo4j() :: String.t()
  def neo4j, do: @neo4j

  @doc "Sink type identifier for the in-memory graph sink."
  @spec in_memory_graph() :: String.t()
  def in_memory_graph, do: @in_memory_graph

  @doc """
  Sink type identifier for an external service sink.

  It is not a default sink type: it needs the service and operations it writes through, which a
  read model declares with `external_service_sink:` (see `Cratis.Chronicle.Sinks.ExternalServiceSink`).
  """
  @spec external_service() :: String.t()
  def external_service, do: @external_service

  @doc """
  Resolves an atom sink type name to its string identifier.

  Accepts `:mongodb`, `:sql`, `:in_memory`, `:none`, `:neo4j`, or `:in_memory_graph`.
  Raises `ArgumentError` for unknown values.
  """
  @spec resolve(atom() | String.t()) :: String.t()
  def resolve(:mongodb), do: @mongodb
  def resolve(:sql), do: @sql
  def resolve(:in_memory), do: @in_memory
  def resolve(:none), do: @none
  def resolve(:neo4j), do: @neo4j
  def resolve(:in_memory_graph), do: @in_memory_graph
  def resolve(value) when is_binary(value), do: value

  def resolve(other) do
    raise ArgumentError,
          "Unknown sink type: #{inspect(other)}. " <>
            "Use :mongodb, :sql, :in_memory, :none, :neo4j, or :in_memory_graph, or pass a string identifier directly."
  end
end
