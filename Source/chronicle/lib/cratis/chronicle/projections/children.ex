# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.Children do
  @moduledoc """
  Builds the kernel's definition of a read model's **child collections**: lists on the parent
  that grow, change and shrink as events arrive. Mirrors the .NET client's `[ChildrenFrom<T>]` /
  `ChildrenBuilder`.

  Child collections are declared with `Cratis.Chronicle.Projections.Definition.children/4`:

      @impl true
      def define(projection) do
        projection
        |> from(MyApp.Events.BasketCreated, set: [basket_id: :event_source_id])
        |> children(:items, [identified_by: :item_id], fn items ->
          items
          |> from(MyApp.Events.ItemAdded,
            key: :item_id,
            parent_key: :event_source_id,
            set: [item_id: :item_id, name: :name, quantity: :quantity]
          )
          |> from(MyApp.Events.QuantityIncreased,
            key: :item_id,
            parent_key: :event_source_id,
            add: [quantity: :amount]
          )
          |> removed_with(MyApp.Events.ItemRemoved, key: :item_id, parent_key: :event_source_id)
        end)
      end

  `identified_by` names the property of a child that identifies it. Inside the function `from/3`,
  `join/3`, `removed_with/3`, `removed_with_join/3`, `clear_with/4`, `from_every/2` and a nested
  `children/4` take the same options as on the read model itself. `key` is the expression that
  identifies the child an event applies to and `parent_key` identifies the parent it belongs to
  (both default to the event source id).

  ## One-line form

  A child collection that only ever grows from a single event does not need a function:

      |> children(:entries,
        from: MyApp.Events.EntryAdded,
        identified_by: :entry_id,
        key: :entry_id,
        set: [entry_id: :entry_id, name: :name]
      )

  ## Ordering

  New children are appended by default. `prepend: true` inserts them first, and `order_by`
  inserts them in order of a child property — `order_by: :position` (ascending),
  `order_by: [asc: :position]` or `order_by: [desc: :position]`. Ordering only decides where a
  new child is inserted; a child that later changes keeps its place. Use one of `prepend` and
  `order_by`. Ordering needs Chronicle 19.150.0 or later.

  ## Join `on:` inside children

  Unlike a root `join/3`, a join inside a child collection does not require `:on` — it defaults
  to the collection's `identified_by`, because a child is always joined by its own identifying
  property. An `:on` that disagrees with `identified_by` is accepted with a warning, since the
  kernel still joins by `identified_by`.
  """

  alias Cratis.Chronicle.Projections.Children.Ordering
  alias Cratis.Chronicle.Projections.Validation

  alias Cratis.Chronicle.Registration.Coordinator

  alias Cratis.Chronicle.Contracts.Projections.{
    ChildrenDefinition,
    FromDefinition,
    FromEveryDefinition,
    JoinDefinition,
    KeyValuePair_EventType_FromDefinition,
    KeyValuePair_EventType_JoinDefinition,
    KeyValuePair_EventType_RemovedWithDefinition,
    KeyValuePair_EventType_RemovedWithJoinDefinition,
    RemovedWithDefinition,
    RemovedWithJoinDefinition
  }

  @doc false
  # Builds the `Children` map of a projection definition from the `{name, opts, declarations}`
  # entries the macro collected. `model_module` resolves the key expressions' error messages.
  @spec build_map([tuple()], module()) :: %{String.t() => struct()}
  def build_map(children, model_module) do
    Map.new(children, fn {name, opts, declarations} ->
      {to_string(name), build_definition(name, opts, declarations, model_module)}
    end)
  end

  defp build_definition(name, opts, declarations, model_module) do
    identified_by =
      case Keyword.fetch(opts, :identified_by) do
        {:ok, property} ->
          to_string(property)

        :error ->
          raise ArgumentError,
                "children #{inspect(name)} on #{inspect(model_module)} requires :identified_by " <>
                  "(the property of a child that identifies it)"
      end

    from = for {:from, event, o} <- declarations, do: from_entry(event, o, model_module)

    join =
      for {:join, event, o} <- declarations,
          do: join_entry(event, o, identified_by, model_module)

    removed_with =
      for {:removed_with, event, o} <- declarations,
          do: removed_with_entry(event, o, model_module)

    removed_with_join =
      for {:removed_with_join, event, o} <- declarations,
          do: removed_with_join_entry(event, o, model_module)

    nested = for {:children, n, o, d} <- declarations, do: {n, o, d}

    all =
      case for({:from_every, o} <- declarations, do: o) do
        [] ->
          nil

        every ->
          struct(FromEveryDefinition,
            Properties:
              every
              |> Enum.map(&Coordinator.build_properties/1)
              |> Enum.reduce(%{}, &Map.merge(&2, &1)),
            IncludeChildren: Enum.any?(every, &Keyword.get(&1, :include_children, false))
          )
      end

    struct(ChildrenDefinition,
      IdentifiedBy: identified_by,
      From: from,
      Join: join,
      RemovedWith: removed_with,
      RemovedWithJoin: removed_with_join,
      Children: build_map(nested, model_module),
      All: all
    )
    |> Ordering.put_definition(opts)
  end

  defp from_entry(event, opts, model_module) do
    struct(KeyValuePair_EventType_FromDefinition,
      Key: Coordinator.proto_event_type(event),
      Value:
        struct(FromDefinition,
          Key: key(opts, model_module),
          Properties: Coordinator.build_properties(opts),
          ParentKey: parent_key(opts)
        )
    )
  end

  defp join_entry(event, opts, identified_by, model_module) do
    on =
      Validation.resolve_child_join_on(
        opts,
        identified_by,
        model_module,
        event.__chronicle_event_type__(:id)
      )

    struct(KeyValuePair_EventType_JoinDefinition,
      Key: Coordinator.proto_event_type(event),
      Value:
        struct(JoinDefinition,
          On: on,
          Key: key(opts, model_module),
          Properties: Coordinator.build_properties(opts)
        )
    )
  end

  defp removed_with_entry(event, opts, model_module) do
    struct(KeyValuePair_EventType_RemovedWithDefinition,
      Key: Coordinator.proto_event_type(event),
      Value:
        struct(RemovedWithDefinition,
          Key: key(opts, model_module),
          ParentKey: parent_key(opts)
        )
    )
  end

  defp removed_with_join_entry(event, opts, model_module) do
    struct(KeyValuePair_EventType_RemovedWithJoinDefinition,
      Key: Coordinator.proto_event_type(event),
      Value: struct(RemovedWithJoinDefinition, Key: key(opts, model_module))
    )
  end

  defp key(opts, model_module),
    do:
      opts
      |> Keyword.get(:key, :event_source_id)
      |> Coordinator.resolve_key_expression(model_module)

  # A parent key is an expression like a key, so an event property or :event_source_id works.
  defp parent_key(opts) do
    case Keyword.get(opts, :parent_key) do
      nil -> ""
      parent_key -> Coordinator.resolve_key_expression(parent_key)
    end
  end
end
