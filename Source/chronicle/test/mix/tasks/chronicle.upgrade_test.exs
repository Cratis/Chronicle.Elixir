# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Mix.Tasks.Chronicle.UpgradeTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Chronicle.Upgrade

  @tag :tmp_dir
  test "rewrites a 3.x module in place and leaves the rest", %{tmp_dir: dir} do
    path = Path.join(dir, "event.ex")
    untouched = Path.join(dir, "other.ex")

    File.write!(path, """
    defmodule MyApp.Events.Opened do
      use Chronicle.Events.EventType, id: "opened"
      defstruct owner: ""
    end
    """)

    File.write!(untouched, "defmodule MyApp.Other do\nend\n")

    assert {[^path], []} = Upgrade.execute([dir, Path.join(dir, "missing")], false)

    assert File.read!(path) =~ "use Cratis.Chronicle.Events.EventType\n"
    assert File.read!(path) =~ "field :owner, :string"
  end

  @tag :tmp_dir
  test "writes nothing on a dry run", %{tmp_dir: dir} do
    path = Path.join(dir, "event.ex")

    source =
      "defmodule MyApp.E do\n  use Cratis.Chronicle.Events.EventType\n  defstruct value: 0\nend\n"

    File.write!(path, source)

    assert {[^path], []} = Upgrade.execute([dir], true)
    assert File.read!(path) == source
  end

  @tag :tmp_dir
  test "leaves legacy references and a dynamic module name untouched", %{tmp_dir: dir} do
    path = Path.join(dir, "reactor.ex")

    source = """
    defmodule MyApp.Parent do
      defmodule __MODULE__.Child do
        use Chronicle.Reactors.Reactor
        @handles Chronicle.Events.A
      end
    end
    """

    File.write!(path, source)

    assert {[], [notice]} = Upgrade.execute([dir], false)
    assert File.read!(path) == source
    assert notice =~ path
    assert notice =~ "__MODULE__.Child"
    assert notice =~ "@handles: Chronicle.Events.A"
  end

  @tag :tmp_dir
  test "formats only the literal changed path", %{tmp_dir: dir} do
    changed = Path.join(dir, "r[1].ex")
    observer = Path.join(dir, "r1.ex")
    source = "defmodule MyApp.R do\nuse Chronicle.Reactors.Reactor\nend\n"
    File.write!(observer, source)

    File.write!(changed, """
    defmodule MyApp.Event do
    use Cratis.Chronicle.Events.EventType
    defstruct value: 0
    end
    """)

    # A separate VM exercises the real Mix formatter without sharing task state or System.halt/1.
    {output, 1} =
      System.cmd("mix", ["chronicle.upgrade", changed, observer],
        env: [{"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    assert output =~ "rewrote #{changed}"
    assert output =~ "MyApp.R"
    assert File.read!(observer) == source
    assert File.read!(changed) =~ "\n  schema do\n    field"
  end
end
