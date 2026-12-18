# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Upgrade.V5 do
  @moduledoc """
  Rewrites Elixir source written against Chronicle 4.x to the 5.0 declarations.

  Used by `mix chronicle.upgrade`.
  Each rewrite edits only the code it changes, so comments and layout elsewhere are kept:

    * `defstruct` in an event type or read model becomes a `schema` block. Field types come
      from the `types:` option and the defaults; `pii` and `encrypted` field declarations become
      field options.
    * Files that may contain a reactor or reducer are left untouched. Notices show their
      declared `@handles` and `@observes` values for manual review of the inferred subscription.
    * The projection macros of a read model, declarative projection or global handler (`from`,
      `join`, `children` and the rest) become one `define/1` pipeline.
    * With `pin_ids: true`, an artifact that relied on a 4.x derived id gets that id pinned with
      `id:`, and an explicit `id:` equal to the 5.0 derived id is removed, so no stored id
      changes.

  `rewrite/2` returns the new source and the notices for anything it left for a person to check.
  """

  @event_type [:Cratis, :Chronicle, :Events, :EventType]
  @read_model [:Cratis, :Chronicle, :ReadModels, :ReadModel]
  @global_handler [:Cratis, :Chronicle, :Projections, :GlobalHandler]

  @observers %{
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
        case held_notices(ast, nil, source, %{}) do
          [] -> rewrite_other_files(ast, source, opts)
          notices -> {source, notices}
        end

      {:error, _} ->
        {source,
         [
           "could not be parsed, so it was not rewritten; review the 5.0 inferred subscription by hand"
         ]}
    end
  end

  defp rewrite_other_files(ast, source, opts) do
    {ast, source} = rename_legacy(ast, source, opts)

    {patches, notices} =
      ast
      |> modules()
      |> Enum.map(&module_patches(&1, source, opts))
      |> Enum.reduce({[], []}, fn {p, n}, {ps, ns} -> {ps ++ p, ns ++ n} end)

    {Sourceror.patch_string(source, patches), notices}
  end

  # The Mix task also upgrades 3.x references, but never before classifying the original file.
  defp rename_legacy(ast, source, opts) do
    if opts[:rename_legacy] do
      case Regex.replace(~r/(?<![\w.])Chronicle\./, source, "Cratis.Chronicle.") do
        ^source -> {ast, source}
        renamed -> {Sourceror.parse_string!(renamed), renamed}
      end
    else
      {ast, source}
    end
  end

  # Every defmodule with its full name and the statements of its body, nested modules included:
  # `defmodule Inner` inside `defmodule MyApp.Outer` is `MyApp.Outer.Inner`, as Elixir names it.
  defp modules(ast, prefix \\ [])

  defp modules({:defmodule, _, [{:__aliases__, _, parts}, [{_do, body}]]}, prefix) do
    name = prefix ++ parts
    [{name, statements(body)} | modules(body, name)]
  end

  defp modules({_form, _meta, args}, prefix) when is_list(args),
    do: Enum.flat_map(args, &modules(&1, prefix))

  defp modules(list, prefix) when is_list(list), do: Enum.flat_map(list, &modules(&1, prefix))
  defp modules({left, right}, prefix), do: modules(left, prefix) ++ modules(right, prefix)
  defp modules(_node, _prefix), do: []

  # The aliases a module declares, as short name => full alias parts.
  defp aliases(stmts) do
    Enum.reduce(stmts, %{}, fn
      {:alias, _, [{:__aliases__, _, parts}]}, acc ->
        Map.put(acc, List.last(parts), parts)

      {:alias, _, [{:__aliases__, _, parts}, opts]}, acc when is_list(opts) ->
        case Enum.find(opts, fn {key, _} -> key_name(key) == :as end) do
          {_, {:__aliases__, _, [as]}} -> Map.put(acc, as, parts)
          _ -> Map.put(acc, List.last(parts), parts)
        end

      {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, children}]}, acc ->
        Enum.reduce(children, acc, fn
          {:__aliases__, _, parts}, acc -> Map.put(acc, List.last(parts), base ++ parts)
          _, acc -> acc
        end)

      _, acc ->
        acc
    end)
  end

  defp resolve([first | rest] = parts, aliases) do
    case Map.fetch(aliases, first) do
      {:ok, full} -> full ++ rest
      :error -> parts
    end
  end

  defp statements({:__block__, _, stmts}) when is_list(stmts), do: stmts
  defp statements(stmt), do: [stmt]

  defp module_patches({parts, stmts}, source, opts) do
    aliases = aliases(stmts)

    uses =
      for {:use, _, [{:__aliases__, _, alias} | _]} = node <- stmts,
          do: {resolve(alias, aliases), node}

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

    projection =
      if kind == :read_model, do: projection_patches(stmts, source, "projection"), else: []

    {merge_use(schema_patches ++ id_patches, use_node, source) ++ projection,
     notices ++ id_notices}
  end

  defp use_patches(@global_handler, _use_node, _parts, stmts, source, _opts),
    do: {projection_patches(stmts, source, "handler"), []}

  defp use_patches(alias, use_node, parts, stmts, source, opts) do
    case Map.fetch(@observers, alias) do
      {:ok, kind} ->
        {id_patches, id_notices} = id_patches(kind, use_node, parts, opts)

        projection =
          if kind == :projection, do: projection_patches(stmts, source, "projection"), else: []

        {merge_use(id_patches, use_node, nil) ++ projection, id_notices}

      :error ->
        {[], []}
    end
  end

  # --- projections -----------------------------------------------------------------------

  @projection_calls [
    :from,
    :join,
    :removed_with,
    :removed_with_join,
    :clear_with,
    :from_every,
    :no_auto_map,
    :children,
    :variant_of,
    :enters_on
  ]

  # The projection macros of a module become one define/1 pipeline, written where the first of
  # them was; the others are removed.
  defp projection_patches(stmts, source, variable) do
    case Enum.filter(stmts, &projection_call?/1) do
      [] ->
        []

      [first | rest] ->
        steps = Enum.map([first | rest], &step(&1, source))

        define =
          "@impl true\ndef define(#{variable}) do\n  #{variable}\n" <>
            Enum.map_join(steps, "", &"  |> #{indent(&1, 2)}\n") <> "end"

        [%{range: Sourceror.get_range(first), change: define} | Enum.map(rest, &remove_lines/1)]
    end
  end

  defp projection_call?({call, _, args}) when call in @projection_calls and is_list(args),
    do: true

  defp projection_call?(_), do: false

  # One pipeline step from a macro call: `from Event, set: [...]` becomes `from(Event, set: [...])`.
  defp step({:children, _, args}, source) do
    case args do
      [name, [{{:__block__, _, [:do]}, block}]] ->
        children_step(name, nil, block, source)

      [name, opts, [{{:__block__, _, [:do]}, block}]] ->
        children_step(name, opts, block, source)

      [name, opts] ->
        "children(#{slice(source, name)}, #{args_text(opts, source)})"
    end
  end

  defp step({call, _, args}, source),
    do: "#{call}(#{Enum.map_join(args, ", ", &args_text(&1, source))})"

  defp children_step(name, opts, block, source) do
    variable =
      case literal(name) do
        atom when is_atom(atom) -> Atom.to_string(atom)
        _ -> "child"
      end

    opts_text = if opts, do: "[#{args_text(opts, source)}]", else: "[]"

    steps =
      block |> statements() |> Enum.filter(&projection_call?/1) |> Enum.map(&step(&1, source))

    "children(#{slice(source, name)}, #{opts_text}, fn #{variable} ->\n  #{variable}\n" <>
      Enum.map_join(steps, "", &"  |> #{indent(&1, 2)}\n") <> "end)"
  end

  # A trailing keyword list is written without brackets, so it has no node of its own.
  defp args_text([{key, _} | _] = keywords, source) when is_tuple(key) do
    {_, last} = List.last(keywords)
    from = Sourceror.get_range(key).start
    to = Sourceror.get_range(last).end
    slice_range(source, from, to)
  end

  defp args_text(node, source), do: slice(source, node)

  defp indent(text, by) do
    [head | tail] = String.split(text, "\n")
    Enum.join([head | Enum.map(tail, &(String.duplicate(" ", by) <> &1))], "\n")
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

        # The comments around the `use` stay in the source; rendering them again would repeat them.
        meta = Keyword.drop(meta, [:leading_comments, :trailing_comments])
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

  # --- observer and opaque declarations -------------------------------------------------

  @manual_uses [
    [:Cratis, :Chronicle, :Reactors, :Reactor],
    [:Cratis, :Chronicle, :Reducers, :Reducer]
  ]
  @known_uses [
    @event_type,
    @read_model,
    @global_handler,
    [:Cratis, :Chronicle, :Schema],
    [:Cratis, :Chronicle, :Events, :Constraint],
    [:Cratis, :Chronicle, :Events, :Migration],
    [:ExUnit, :Case],
    [:ExUnit, :CaseTemplate] | Map.keys(@observers)
  ]
  @subscription_attributes [:handles, :observes]

  # Unknown uses and module-level macros can generate declarations. Never expand them: if
  # we cannot classify a file from its text, do not run any part of the source upgrade on it.
  defp held_notices(body, name, source, inherited_aliases) do
    stmts = statements(body)
    aliases = Map.merge(inherited_aliases, aliases(stmts))
    opaque? = not static_name?(name) or Enum.any?(stmts, &opaque_statement?/1)
    signals = if opaque?, do: [:opaque], else: []

    {_, {signals, nested}} =
      Macro.prewalk(body, {signals, []}, fn
        {:defmodule, _, [child, [{_do, child_body}]]}, {signals, nested} ->
          {nil, {signals, [held_notices(child_body, child, source, aliases) | nested]}}

        {:quote, _, _}, {signals, nested} ->
          {nil, {[:opaque | signals], nested}}

        node, {signals, nested} ->
          {node, {collect_signal(node, aliases, signals), nested}}
      end)

    nested = nested |> Enum.reverse() |> List.flatten()

    # An alias alone holds the file, but does not need a second notice when a nested
    # module has already been flagged.
    if signals == [] or (nested != [] and Enum.all?(signals, &(&1 == :alias))) do
      nested
    else
      [observer_notice(Enum.reverse(signals), name, source) | nested]
    end
  end

  defp static_name?(nil), do: true
  defp static_name?({:__aliases__, _, parts}), do: Enum.all?(parts, &is_atom/1)
  defp static_name?(_name), do: false

  defp opaque_statement?({call, _, args}) when is_list(args) do
    call not in [
      :__block__,
      :defmodule,
      :alias,
      :import,
      :require,
      :use,
      :@,
      :def,
      :defp,
      :defmacro,
      :defmacrop,
      :defguard,
      :defguardp,
      :defstruct,
      :defexception,
      :defoverridable,
      :schema,
      :pii,
      :encrypted,
      :unique,
      :unique_event_type,
      :remove_constraint,
      :closes_stream,
      :subject,
      :test,
      :describe,
      :setup,
      :setup_all,
      :doctest
    ] and call not in @projection_calls
  end

  defp opaque_statement?(_stmt), do: false

  defp collect_signal({:@, _, [{attribute, _, args}]}, _aliases, signals)
       when attribute in @subscription_attributes do
    [{attribute, List.first(args || [])} | signals]
  end

  defp collect_signal({:@, _, [{callback, _, _}]}, _aliases, signals)
       when callback in [:before_compile, :on_definition],
       do: [:opaque | signals]

  defp collect_signal({:use, _, [module | _]}, aliases, signals) do
    targets = module |> alias_parts() |> candidate_targets(aliases)

    cond do
      Enum.any?(targets, &(&1 in @manual_uses)) -> [:observer | signals]
      Enum.any?(targets, &(&1 in @known_uses)) -> signals
      true -> [:opaque | signals]
    end
  end

  defp collect_signal({:alias, _, _} = node, aliases, signals) do
    observer_alias? =
      [node]
      |> aliases()
      |> Map.values()
      |> Enum.flat_map(&candidate_targets(&1, aliases))
      |> Enum.any?(&(&1 in @manual_uses))

    if observer_alias?, do: [:alias | signals], else: signals
  end

  defp collect_signal(
         {{:., _, [{:__aliases__, _, [:Module]}, :put_attribute]}, _, _},
         _,
         signals
       ),
       do: [:opaque | signals]

  defp collect_signal(_node, _aliases, signals), do: signals

  defp alias_parts({:__aliases__, _, parts}), do: parts
  defp alias_parts(_module), do: []

  defp candidate_targets([], _aliases), do: []

  defp candidate_targets(parts, aliases),
    do: Enum.map([parts, resolve(parts, aliases)], &normalize_target/1)

  defp normalize_target([:"Elixir" | parts]), do: normalize_target(parts)
  defp normalize_target([:Chronicle | parts]), do: [:Cratis, :Chronicle | parts]
  defp normalize_target(parts), do: parts

  defp observer_notice(signals, name, source) do
    subject = if name, do: slice(source, name), else: "file"
    reason = if :opaque in signals, do: " (not statically classifiable)", else: ""
    handles = declared_values(signals, :handles, source)
    observes = declared_values(signals, :observes, source)

    "#{subject}: left unchanged#{reason}; @handles: #{handles}; @observes: #{observes}; " <>
      "review the 5.0 inferred subscription by hand"
  end

  defp declared_values(signals, attribute, source) do
    case for({^attribute, value} <- signals, value != nil, do: slice(source, value)) do
      [] -> "(none declared)"
      values -> Enum.join(values, ", ")
    end
  end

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
      [first | _] when is_binary(first) -> {"{:list, :string}", text, nil}
      [first | _] when is_integer(first) -> {"{:list, :integer}", text, nil}
      [{:__block__, _, [first]} | _] when is_binary(first) -> {"{:list, :string}", text, nil}
      [{:__block__, _, [first]} | _] when is_integer(first) -> {"{:list, :integer}", text, nil}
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
    slice_range(source, range.start, range.end)
  end

  defp slice_range(source, start, stop) do
    range = %{start: start, end: stop}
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
