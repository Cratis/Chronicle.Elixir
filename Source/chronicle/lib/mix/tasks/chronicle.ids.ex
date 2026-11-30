# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Mix.Tasks.Chronicle.Ids do
  @shortdoc "Lists the id of every Chronicle artifact and the id it would derive"

  @moduledoc """
  Lists every event type, read model, reactor, reducer and projection of an OTP application with
  the id it registers under, whether that id is pinned with `id:`, and the id
  `Cratis.Chronicle.Ids` would derive for it.

  A pinned id that differs from the derived one is an artifact you can move to its derived id: drop
  the `id:` and migrate the stored data (see *Moving to derived ids* in the upgrading guide).

  ## Usage

      mix chronicle.ids --otp-app my_app
      mix chronicle.ids --otp-app my_app --movable

  ## Options

    * `--otp-app` — **(required)** the OTP application to list artifacts from.
    * `--movable` — list only the artifacts whose pinned id differs from the derived one.

  ## Exit codes

    * `0` — listed.
    * `2` — could not run: `--otp-app` missing or an unrecognized option.
  """

  use Mix.Task

  alias Cratis.Chronicle.Ids

  @kinds [
    event_types: {:event_type, :__chronicle_event_type__},
    read_models: {:read_model, :__chronicle_read_model__},
    reactors: {:reactor, :__chronicle_reactor__},
    reducers: {:reducer, :__chronicle_reducer__},
    projections: {:projection, :__chronicle_projection__}
  ]

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("compile")
    {output, code} = execute(args)
    Mix.shell().info(output)
    if code != 0, do: System.halt(code)
  end

  @doc false
  @spec execute([String.t()]) :: {String.t(), 0 | 2}
  def execute(args) do
    {opts, _rest, invalid} =
      OptionParser.parse(args, strict: [otp_app: :string, movable: :boolean])

    cond do
      invalid != [] ->
        {"Unrecognized option(s): #{inspect(invalid)}", 2}

      is_nil(Keyword.get(opts, :otp_app)) ->
        {"--otp-app is required", 2}

      true ->
        otp_app = opts |> Keyword.fetch!(:otp_app) |> String.to_atom()
        Application.ensure_loaded(otp_app)

        otp_app
        |> Cratis.Chronicle.Artifacts.discover()
        |> entries()
        |> filter(Keyword.get(opts, :movable, false))
        |> format()
        |> then(&{&1, 0})
    end
  end

  @doc false
  @spec entries(map()) :: [map()]
  def entries(discovered) do
    for {key, {kind, introspection}} <- @kinds,
        module <- Map.get(discovered, key, []),
        # A previous generation of an event type shares the id of its current one.
        not generation_of_another?(kind, module) do
      id = apply(module, introspection, [:id])
      source = apply(module, introspection, [:id_source])
      %{kind: kind, module: module, id: id, source: source, derived: Ids.derive(module, kind)}
    end
  end

  defp generation_of_another?(:event_type, module),
    do: module.__chronicle_event_type__(:generation_for) != nil

  defp generation_of_another?(_kind, _module), do: false

  defp filter(entries, false), do: entries
  defp filter(entries, true), do: Enum.filter(entries, &movable?/1)

  defp movable?(entry), do: entry.source == :explicit and entry.id != entry.derived

  defp format([]), do: "No artifacts."

  defp format(entries) do
    rows =
      Enum.map(entries, fn entry ->
        pinned = if entry.source == :explicit, do: "pinned", else: "derived"
        derived = if movable?(entry), do: entry.derived, else: ""
        [to_string(entry.kind), entry.id, pinned, derived, inspect(entry.module)]
      end)

    table([["kind", "id", "source", "derived id (if different)", "module"] | rows])
  end

  defp table(rows) do
    widths =
      rows
      |> Enum.zip_with(& &1)
      |> Enum.map(fn column -> column |> Enum.map(&String.length/1) |> Enum.max() end)

    Enum.map_join(rows, "\n", fn row ->
      row
      |> Enum.zip(widths)
      |> Enum.map_join("  ", fn {cell, width} -> String.pad_trailing(cell, width) end)
      |> String.trim_trailing()
    end)
  end
end
