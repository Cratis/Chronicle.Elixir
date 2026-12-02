# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Ids do
  @moduledoc """
  Derives the id of an artifact that does not declare one with `id:`.

  | Artifact | Derived from | Example |
  |---|---|---|
  | Event type, read model, webhook | the last module segment | `MyApp.Orders.OrderPlaced` → `"order-placed"` |
  | Reactor, reducer, projection, seeder, event store subscription | the full module path | `MyApp.Shipping.Forward` → `"my-app-shipping-forward"` |

  Event source names, graph nodes, edges and views, and captures keep their own naming.

  Event types and read models name a domain fact or a view, so their last segment is distinctive,
  and moving the module between namespaces keeps the id. Observers tend to have generic names
  (`Forward`, `Handler`), so their id carries the whole path.

  The casing is a compile-time setting, kebab-case by default:

      config :cratis_chronicle, :ids, :kebab   # or :snake, :pascal

  An id is persisted: an event type's id is stored with every event, an observer's id keys its
  position and a read model's id is its container name. Pin one with `id:` when you rename or move
  a module whose id must not change.
  """

  @style Application.compile_env(:cratis_chronicle, :ids, :kebab)

  @styles [:kebab, :snake, :pascal]

  @last_segment_kinds [:event_type, :read_model, :webhook]

  unless @style in @styles do
    raise ArgumentError,
          "config :cratis_chronicle, :ids must be one of #{inspect(@styles)}, got: #{inspect(@style)}"
  end

  @typedoc "The kinds of artifact that carry an id."
  @type kind ::
          :event_type
          | :read_model
          | :webhook
          | :reactor
          | :reducer
          | :projection
          | :seeder
          | :event_store_subscription

  @typedoc "How a derived id is cased."
  @type style :: :kebab | :snake | :pascal

  @doc "The configured casing of derived ids."
  @spec style() :: style()
  def style, do: @style

  @doc """
  Derives the id of `module` as an artifact of `kind`, in the configured casing.

      iex> Cratis.Chronicle.Ids.derive(MyApp.Orders.OrderPlaced, :event_type)
      "order-placed"

      iex> Cratis.Chronicle.Ids.derive(MyApp.Shipping.Forward, :reactor)
      "my-app-shipping-forward"
  """
  @spec derive(module(), kind()) :: String.t()
  def derive(module, kind), do: derive(module, kind, @style)

  @doc """
  Derives the id of `module` as an artifact of `kind` in the given casing.

      iex> Cratis.Chronicle.Ids.derive(MyApp.Orders.OrderPlaced, :event_type, :pascal)
      "OrderPlaced"

      iex> Cratis.Chronicle.Ids.derive(MyApp.Shipping.Forward, :reactor, :snake)
      "my_app_shipping_forward"
  """
  @spec derive(module(), kind(), style()) :: String.t()
  def derive(module, kind, style) when is_atom(module) do
    segments = Module.split(module)

    segments =
      if kind in @last_segment_kinds, do: [List.last(segments)], else: segments

    format(segments, style)
  end

  @doc """
  The id 4.x derived for `module` as an artifact of `kind`, when it declared none.

  Upgrades use it to pin the id an existing artifact is stored under. Event types had no
  derived id in 4.x, and a seeder's id is not stored, so they return `nil`.
  """
  @spec legacy(module(), kind()) :: String.t() | nil
  def legacy(_module, kind) when kind in [:event_type, :seeder], do: nil

  def legacy(module, kind) when kind in [:reactor, :reducer, :event_store_subscription],
    do: to_string(module)

  def legacy(module, kind) when kind in [:read_model, :projection, :webhook],
    do: module |> Module.split() |> List.last()

  @doc """
  Raises when two artifacts would register under the same id: two reactors, reducers or
  projections (they share one observer namespace), two read models (one container each), or two
  event types whose ids were both derived, such as `MyApp.Billing.Created` and
  `MyApp.Orders.Created`.

  Takes the artifact modules by kind, as the client holds them.
  """
  @spec check_unique!(keyword([module()])) :: :ok
  def check_unique!(artifacts) do
    observers =
      for {kind, introspection} <- [
            reactors: :__chronicle_reactor__,
            reducers: :__chronicle_reducer__,
            projections: :__chronicle_projection__
          ],
          module <- Keyword.get(artifacts, kind, []),
          do: {apply(module, introspection, [:id]), module}

    read_models =
      for module <- Keyword.get(artifacts, :read_models, []),
          do: {module.__chronicle_read_model__(:id), module}

    event_types =
      for module <- Keyword.get(artifacts, :event_types, []),
          module.__chronicle_event_type__(:id_source) == :derived,
          do: {module.__chronicle_event_type__(:id), module}

    Enum.each(
      [{"observers", observers}, {"read models", read_models}, {"event types", event_types}],
      fn {what, entries} -> reject_duplicates!(what, entries) end
    )
  end

  defp reject_duplicates!(what, entries) do
    entries
    |> Enum.uniq()
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.find(fn {_id, modules} -> length(modules) > 1 end)
    |> case do
      nil ->
        :ok

      {id, modules} ->
        raise ArgumentError,
              "#{Enum.map_join(modules, " and ", &inspect/1)} are #{what} with the same id " <>
                "#{inspect(id)}. Give one of them its own id with `id:`"
    end
  end

  defp format(segments, :pascal), do: Enum.join(segments, ".")

  defp format(segments, :kebab), do: segments |> Enum.map(&words/1) |> Enum.join("-")

  defp format(segments, :snake),
    do: segments |> Enum.map(&(&1 |> words() |> String.replace("-", "_"))) |> Enum.join("_")

  defp words(segment), do: segment |> Macro.underscore() |> String.replace("_", "-")
end
