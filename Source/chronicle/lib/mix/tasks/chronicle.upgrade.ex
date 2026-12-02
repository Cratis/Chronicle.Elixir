# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Mix.Tasks.Chronicle.Upgrade do
  @shortdoc "Rewrites an application written for cratis_chronicle 4.x to 5.0"

  @moduledoc """
  Rewrites an application's code from `cratis_chronicle` 3.x or 4.x to 5.0. Bump the dependency to
  `~> 5.0`, run `mix deps.get`, then:

      mix chronicle.upgrade

  The task does not compile your application, which no longer compiles against 5.0 until it has
  run. It rewrites `lib` and `test` (or the paths you give), formats the files it changed and prints
  everything that needs a person. Review the result with `git diff`.

    * `Chronicle.` module references become `Cratis.Chronicle.` (the 4.0 rename).
    * The 5.0 declarations, see `Cratis.Chronicle.Upgrade.V5`: `defstruct` becomes a `schema`
      block, `@handles` is removed, projection macros become a `define/1` pipeline, and every id
      whose 5.0 default differs from the id the application registered under is pinned with
      `id:`, so no observer, read model or event type changes id.

  ## Usage

      mix chronicle.upgrade
      mix chronicle.upgrade --dry-run
      mix chronicle.upgrade lib/my_app/events

  ## Options

    * `--dry-run` — list the files that would change and the notices, without writing.

  ## Exit codes

    * `0` — rewritten (or nothing to do).
    * `1` — rewritten, with notices to act on before the application compiles.
  """

  use Mix.Task

  alias Cratis.Chronicle.Upgrade.V5

  @impl Mix.Task
  def run(args) do
    {opts, paths} = OptionParser.parse!(args, strict: [dry_run: :boolean])
    paths = if paths == [], do: ["lib", "test"], else: paths
    {changed, notices} = execute(paths, Keyword.get(opts, :dry_run, false))
    notices = notices ++ formatter_notice()

    shell = Mix.shell()
    Enum.each(changed, &shell.info("rewrote #{&1}"))
    Enum.each(notices, &shell.error/1)

    unless opts[:dry_run] or changed == [] do
      Mix.Task.run("format", changed)
    end

    Mix.shell().info(summary(changed, notices))
    if notices != [], do: System.halt(1)
  end

  @doc false
  # Rewrites the Elixir files under `paths`; returns the changed files and the notices.
  @spec execute([String.t()], boolean()) :: {[String.t()], [String.t()]}
  def execute(paths, dry_run?) do
    paths
    |> Enum.flat_map(&files/1)
    |> Enum.reduce({[], []}, fn path, {changed, notices} ->
      source = File.read!(path)
      {content, file_notices} = rewrite(source)
      file_notices = Enum.map(file_notices, &"#{path}: #{&1}")

      if content == source do
        {changed, notices ++ file_notices}
      else
        unless dry_run?, do: File.write!(path, content)
        {changed ++ [path], notices ++ file_notices}
      end
    end)
  end

  @doc false
  @spec rewrite(String.t()) :: {String.t(), [String.t()]}
  def rewrite(source) do
    source
    |> then(&Regex.replace(~r/(?<![\w.])Chronicle\./, &1, "Cratis.Chronicle."))
    |> V5.rewrite()
  end

  defp files(path) do
    cond do
      File.dir?(path) -> Path.wildcard(Path.join(path, "**/*.{ex,exs}"))
      File.regular?(path) -> [path]
      true -> []
    end
  end

  # `field` and the other declarations format without parentheses only when the formatter
  # imports them from the dependency.
  defp formatter_notice do
    case File.read(".formatter.exs") do
      {:ok, content} ->
        if String.contains?(content, "cratis_chronicle"),
          do: [],
          else: [
            ".formatter.exs: add :cratis_chronicle to import_deps so `field` keeps no parentheses"
          ]

      {:error, _} ->
        []
    end
  end

  defp summary(changed, notices) do
    """
    #{length(changed)} file(s) rewritten, #{length(notices)} notice(s).
    Ids whose 5.0 default differs were pinned with id:, so nothing stored moves. To move to the
    derived ids later, see `mix chronicle.ids --otp-app <app> --movable` and the upgrading guide.
    """
  end
end
