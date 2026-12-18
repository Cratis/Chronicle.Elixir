# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Events.UniqueModeTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Events.Constraints

  defmodule Default do
    use Cratis.Chronicle.Events.EventType, id: "mode-default"

    schema do
      field :email, :string
    end

    unique(:email)
  end

  defmodule PerValue do
    use Cratis.Chronicle.Events.EventType, id: "mode-per-value"

    schema do
      field :code, :string
    end

    unique(:code, mode: :per_value)
  end

  defp mode(module) do
    [definition] = Constraints.from_event_types([module])
    {constraint, _} = Constraints.build_constraint(definition)
    constraint |> Map.fetch!(:Definition) |> Map.fetch!(:Value0) |> Map.fetch!(:Mode)
  end

  test "the default mode keeps one value per event source" do
    assert mode(Default) == :PerEventSource
  end

  test "per_value retains every value until a removal event releases it" do
    assert mode(PerValue) == :PerValue
  end

  # Standard error is shared with every module compiling concurrently, so keep
  # only the warnings raised by the evaluated source (reported against nofile).
  defp compile_warnings(source) do
    :stderr
    |> ExUnit.CaptureIO.capture_io(fn -> Code.eval_string(source) end)
    |> String.split("\n\n")
    |> Enum.filter(&(&1 =~ "nofile"))
    |> Enum.map_join(&(&1 <> "\n\n"))
  end

  test "an unknown mode warns at compile time and still raises when the definition is built" do
    warnings =
      compile_warnings("""
      defmodule Cratis.Chronicle.Events.UniqueModeTest.BadMode do
        use Cratis.Chronicle.Events.EventType, id: "mode-bad"
        schema do
          field :code, :string
        end
        unique(:code, mode: :sideways)
      end
      """)

    assert warnings =~ "invalid :mode :sideways"
    assert warnings =~ "Cratis.Chronicle.Events.UniqueModeTest.BadMode"

    assert_raise ArgumentError, ~r/unknown :mode :sideways/, fn ->
      Constraints.from_event_types([Cratis.Chronicle.Events.UniqueModeTest.BadMode])
    end
  end

  test "an unknown unique/2 option warns at compile time and is ignored" do
    warnings =
      compile_warnings("""
      defmodule Cratis.Chronicle.Events.UniqueModeTest.BadOption do
        use Cratis.Chronicle.Events.EventType, id: "mode-bad-option"
        schema do
          field :code, :string
        end
        unique(:code, not_a_real_option: true)
      end
      """)

    assert warnings =~ "unique/2 has unknown option(s) [:not_a_real_option]"
    assert [_] = Constraints.from_event_types([Cratis.Chronicle.Events.UniqueModeTest.BadOption])
  end

  test "an invalid unique/2 scope warns at compile time" do
    warnings =
      compile_warnings("""
      defmodule Cratis.Chronicle.Events.UniqueModeTest.BadScope do
        use Cratis.Chronicle.Events.EventType, id: "mode-bad-scope"
        schema do
          field :code, :string
        end
        unique(:code, scope: :sideways)
      end
      """)

    assert warnings =~ "invalid :scope [:sideways]"
  end

  test "an unknown unique_event_type/1 option warns at compile time" do
    warnings =
      compile_warnings("""
      defmodule Cratis.Chronicle.Events.UniqueModeTest.BadUniqueEventTypeOption do
        use Cratis.Chronicle.Events.EventType, id: "mode-bad-uet-option"
        schema do
        end
        unique_event_type(mode: :per_value)
      end
      """)

    assert warnings =~ "unique_event_type/1 has unknown option(s) [:mode]"
  end

  test "options that are not a literal keyword list are not validated at compile time" do
    assert compile_warnings("""
           defmodule Cratis.Chronicle.Events.UniqueModeTest.AttributeOpts do
             use Cratis.Chronicle.Events.EventType, id: "mode-attribute-opts"
             schema do
               field :code, :string
             end
             @opts [mode: :per_value]
             unique(:code, @opts)
           end
           """) == ""
  end
end
