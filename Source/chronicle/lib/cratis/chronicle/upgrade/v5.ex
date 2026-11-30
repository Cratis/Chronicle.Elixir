# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

if Code.ensure_loaded?(Sourceror) do
  defmodule Cratis.Chronicle.Upgrade.V5 do
    @moduledoc """
    Rewrites Elixir source written against Chronicle 4.x to the 5.0 declarations.

    Used by `mix cratis_chronicle.upgrade` (run through `mix igniter.upgrade cratis_chronicle`).
    Each rewrite edits only the code it changes, so comments and layout elsewhere are kept:

      * `defstruct` in an event type or read model becomes a `schema` block. Field types come
        from the `types:` option and the defaults; `pii` and `encrypted` field declarations become
        field options.
      * `@handles` attributes are removed from reactors and reducers.
      * With `pin_ids: true`, an artifact that relied on a 4.x derived id gets that id pinned with
        `id:`, and an explicit `id:` equal to the 5.0 derived id is removed, so no stored id
        changes.

    `rewrite/2` returns the new source and the notices for anything it left for a person to check.
    """

    @event_type [:Cratis, :Chronicle, :Events, :EventType]
    @read_model [:Cratis, :Chronicle, :ReadModels, :ReadModel]

    @observers %{
      [:Cratis, :Chronicle, :Reactors, :Reactor] => :reactor,
      [:Cratis, :Chronicle, :Reducers, :Reducer] => :reducer,
      [:Cratis, :Chronicle, :Projections, :Projection] => :projection,
      [:Cratis, :Chronicle, :WebHooks, :Webhook] => :webhook,
      [:Cratis, :Chronicle, :Seeding, :Seeder] => :seeder,
      [:Cratis, :Chronicle, :EventStoreSubscriptions, :Subscription] => :event_store_subscription
    }

    @typedoc "Something the rewrite could not decide and left for a person."
    @type notice :: String.t()

    @doc """
    Rewrites `source`. Options:

      * `:pin_ids` — pin every id whose 5.0 default differs from the id 4.x derived (default `true`).
    """
    @spec rewrite(String.t(), keyword()) :: {String.t(), [notice()]}
    def rewrite(source, opts \\ []) do
      case Sourceror.parse_string(source) do
        {:ok, ast} ->
          {patches, notices} =
            ast
            |> modules()
            |> Enum.map(&module_patches(&1, source, opts))
            |> Enum.reduce({[], []}, fn {p, n}, {ps, ns} -> {ps ++ p, ns ++ n} end)

          {Sourceror.patch_string(source, patches), notices}

        {:error, _} ->
          {source, []}
      end
    end

    # Every defmodule with the statements of its body, innermost modules included.
    defp modules(ast) do
      {_, found} =
        Macro.prewalk(ast, [], fn
          {:defmodule, _, [{:__aliases__, _, parts}, [{_do, body}]]} = node, acc ->
            {node, [{parts, statements(body)} | acc]}

          node, acc ->
            {node, acc}
        end)

      Enum.reverse(found)
    end

    defp statements({:__block__, _, stmts}) when is_list(stmts), do: stmts
    defp statements(stmt), do: [stmt]

    defp module_patches({parts, stmts}, source, opts) do
      uses = for {:use, _, [{:__aliases__, _, alias} | _]} = node <- stmts, do: {alias, node}

      Enum.reduce(uses, {[], []}, fn {alias, use_node}, {patches, notices} ->
        {p, n} = use_patches(alias, use_node, parts, stmts, source, opts)
        {patches ++ p, notices ++ n}
      end)
    end

    defp use_patches(alias, use_node, parts, stmts, source, opts)
         when alias in [@event_type, @read_model] do
      kind = if alias == @event_type, do: :event_type, else: :read_model
      {schema_patches, notices} = schema_patches(use_node, parts, stmts, source)
      {id_patches, id_notices} = id_patches(kind, use_node, parts, opts)
      {merge_use(schema_patches ++ id_patches, use_node, source), notices ++ id_notices}
    end

    defp use_patches(alias, use_node, parts, stmts, _source, opts) do
      case Map.fetch(@observers, alias) do
        {:ok, kind} ->
          {handles, notices} = handles_patches(kind, stmts)
          {id_patches, id_notices} = id_patches(kind, use_node, parts, opts)
          {handles ++ merge_use(id_patches, use_node, nil), notices ++ id_notices}

        :error ->
          {[], []}
      end
    end

    # --- use options -----------------------------------------------------------------------

    # Option edits on the same `use` are collected as {:use_opts, fun} and applied together.
    defp merge_use(patches, use_node, _source) do
      {option_edits, others} = Enum.split_with(patches, &match?({:use_opts, _}, &1))

      case option_edits do
        [] ->
          others

        edits ->
          {:use, meta, [alias | args]} = use_node
          opts = List.first(args) || []
          new_opts = Enum.reduce(edits, opts, fn {:use_opts, fun}, acc -> fun.(acc) end)
          new_args = if new_opts == [], do: [], else: [new_opts]
          text = Sourceror.to_string({:use, meta, [alias | new_args]})
          [%{range: Sourceror.get_range(use_node), change: text} | others]
      end
    end

    defp drop_option(opts, key), do: Enum.reject(opts, fn {k, _} -> key_name(k) == key end)

    defp put_option(opts, key, value) do
      drop_option(opts, key) ++
        [{{:__block__, [format: :keyword], [key]}, {:__block__, [delimiter: "\""], [value]}}]
    end

    defp option(use_node, key) do
      case use_node do
        {:use, _, [_alias, opts]} when is_list(opts) ->
          Enum.find_value(opts, fn {k, v} -> if key_name(k) == key, do: v end)

        _ ->
          nil
      end
    end

    defp key_name({:__block__, _, [key]}), do: key
    defp key_name(key), do: key

    # --- ids -------------------------------------------------------------------------------

    defp id_patches(kind, use_node, parts, opts) do
      if Keyword.get(opts, :pin_ids, true) do
        module = Module.concat(parts)
        derived = Cratis.Chronicle.Ids.derive(module, kind)

        case option(use_node, :id) do
          nil ->
            case Cratis.Chronicle.Ids.legacy(module, kind) do
              nil -> {[], []}
              ^derived -> {[], []}
              legacy -> {[{:use_opts, &put_option(&1, :id, legacy)}], []}
            end

          {:__block__, _, [^derived]} ->
            {[{:use_opts, &drop_option(&1, :id)}], []}

          _explicit ->
            {[], []}
        end
      else
        {[], []}
      end
    end

    # --- @handles --------------------------------------------------------------------------

    defp handles_patches(kind, stmts) when kind in [:reactor, :reducer] do
      patches =
        for {:@, _, [{:handles, _, _}]} = node <- stmts do
          remove_lines(node)
        end

      {patches, []}
    end

    defp handles_patches(_kind, _stmts), do: {[], []}

    # --- schema ----------------------------------------------------------------------------

    defp schema_patches(use_node, parts, stmts, source) do
      case Enum.find(stmts, &match?({:defstruct, _, _}, &1)) do
        nil ->
          {[], []}

        {:defstruct, _, [fields_ast]} = defstruct ->
          hints = type_hints(option(use_node, :types), source)
          markers = markers(stmts)
          name = inspect(Module.concat(parts))

          {fields, notices} =
            fields_ast
            |> struct_fields()
            |> Enum.map_reduce([], fn {field, default}, notices ->
              {line, notice} = field_line(field, default, hints, markers, source, name)
              {line, notices ++ List.wrap(notice)}
            end)

          # Sourceror indents every following line of a patch to the column it starts at.
          schema = "schema do\n" <> Enum.map_join(fields, "", &"  #{&1}\n") <> "end"

          removals =
            for {call, _, _} = node <- stmts, call in [:pii, :encrypted], do: remove_lines(node)

          typespec =
            for {:@, _, [{:type, _, [{:"::", _, [{:t, _, _} | _]}]}]} = node <- stmts,
                do: remove_lines(node)

          use_edit = if hints == %{}, do: [], else: [{:use_opts, &drop_option(&1, :types)}]

          {[%{range: Sourceror.get_range(defstruct), change: schema}] ++
             removals ++ typespec ++ use_edit, notices}
      end
    end

    defp struct_fields({:__block__, _, [list]}) when is_list(list), do: struct_fields(list)

    defp struct_fields(list) when is_list(list) do
      Enum.map(list, fn
        {key, value} -> {key_name(key), value}
        {:__block__, _, [field]} when is_atom(field) -> {field, nil}
      end)
    end

    defp type_hints(nil, _source), do: %{}

    defp type_hints(types, source) do
      types
      |> unwrap_list()
      |> Map.new(fn {key, value} -> {key_name(key), slice(source, value)} end)
    end

    defp unwrap_list({:__block__, _, [list]}) when is_list(list), do: list
    defp unwrap_list(list) when is_list(list), do: list

    # pii and encrypted declarations, by field.
    defp markers(stmts) do
      Enum.reduce(stmts, %{}, fn
        {:pii, _, [field | rest]}, acc ->
          details = rest |> List.first() |> literal()
          option = if details in [nil, ""], do: "pii: true", else: "pii: #{inspect(details)}"
          Map.update(acc, literal(field), [option], &(&1 ++ [option]))

        {:encrypted, _, [field | rest]}, acc ->
          option =
            case Enum.map(rest, &literal/1) do
              [] -> "encrypted: true"
              [:subject] -> "encrypted: true"
              [scope] -> "encrypted: #{inspect(scope)}"
              [scope, ""] -> "encrypted: #{inspect(scope)}"
              [scope, details] -> "encrypted: {#{inspect(scope)}, #{inspect(details)}}"
            end

          Map.update(acc, literal(field), [option], &(&1 ++ [option]))

        _, acc ->
          acc
      end)
    end

    defp literal({:__block__, _, [value]}), do: value
    defp literal(value), do: value

    defp field_line(field, default, hints, markers, source, module) do
      {type, default_text, notice} =
        field_type(field, default, Map.get(hints, field), source, module)

      options = if default_text, do: ["default: #{default_text}"], else: []
      options = options ++ Map.get(markers, field, [])
      {Enum.join(["field #{inspect(field)}", type | options], ", "), notice}
    end

    # {type source, default source or nil when it is the type's own default, notice}
    defp field_type(_field, nil, hint, _source, _module) when is_binary(hint),
      do: {hint, nil, nil}

    defp field_type(_field, default, hint, source, _module) when is_binary(hint) do
      text = slice(source, default)
      natural = text in ["[]", "%{}", "nil"]
      {hint, if(natural, do: nil, else: text), nil}
    end

    defp field_type(_field, nil, nil, _source, _module), do: {":string", "nil", nil}

    defp field_type(field, default, nil, source, module) do
      text = slice(source, default)

      case literal(default) do
        value when is_binary(value) -> {":string", unless(value == "", do: text), nil}
        value when is_integer(value) -> {":integer", unless(value == 0, do: text), nil}
        value when is_float(value) -> {":float", unless(value == 0.0, do: text), nil}
        value when is_boolean(value) -> {":boolean", if(value, do: text), nil}
        nil -> {":string", "nil", nil}
        value when is_atom(value) -> {":string", text, nil}
        [] -> {"{:list, :string}", nil, nil}
        [{:%, _, [struct, _]} | _] -> {"{:list, #{slice(source, struct)}}", nil, nil}
        [_ | _] -> {"{:list, :string}", text, unknown(module, field)}
        {:%{}, _, []} -> {":map", nil, nil}
        {:%{}, _, _} -> {":map", text, nil}
        {:%, _, [struct, _]} -> {slice(source, struct), text, nil}
        {sigil, _, _} when sigil in [:sigil_U] -> {":datetime", text, nil}
        {sigil, _, _} when sigil in [:sigil_N] -> {":naive_datetime", text, nil}
        {sigil, _, _} when sigil in [:sigil_D] -> {":date", text, nil}
        {sigil, _, _} when sigil in [:sigil_T] -> {":time", text, nil}
        _ -> {":string", text, unknown(module, field)}
      end
    end

    defp unknown(module, field),
      do: "#{module}.#{field}: the field type could not be read from its default; check it"

    defp slice(source, node) do
      range = Sourceror.get_range(node)
      lines = String.split(source, "\n")
      from = range.start[:line]
      to = range.end[:line]

      lines
      |> Enum.slice((from - 1)..(to - 1))
      |> then(fn
        [single] ->
          String.slice(single, (range.start[:column] - 1)..(range.end[:column] - 2)//1)

        [first | rest] ->
          {middle, [last]} = Enum.split(rest, -1)

          Enum.join(
            [String.slice(first, (range.start[:column] - 1)..-1//1)] ++
              middle ++ [String.slice(last, 0..(range.end[:column] - 2)//1)],
            "\n"
          )
      end)
    end

    # Removes the lines a statement occupies, so no blank line or indentation is left behind.
    defp remove_lines(node) do
      range = Sourceror.get_range(node)

      %{
        range: %{
          start: [line: range.start[:line], column: 1],
          end: [line: range.end[:line] + 1, column: 1]
        },
        change: ""
      }
    end
  end
end
