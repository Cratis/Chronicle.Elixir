# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.MigrationTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Events.{MigrationBuilder, Migrators}

  defmodule AccountOpenedV1 do
    use Cratis.Chronicle.Events.EventType, id: "account-opened", generation: 1

    schema do
      field :account_id, :string, default: nil
      field :owner_name, :string, default: nil
      field :initial_balance, :string, default: nil
    end
  end

  defmodule AccountOpened do
    use Cratis.Chronicle.Events.EventType, id: "account-opened", generation: 2

    schema do
      field :account_id, :string, default: nil
      field :full_name, :string, default: nil
      field :initial_balance, :string, default: nil
      field :account_tier, :string, default: nil
    end
  end

  defmodule AccountOpenedV2Migration do
    use Cratis.Chronicle.Events.Migration,
      from: {AccountOpenedV1, generation: 1},
      to: {AccountOpened, generation: 2}

    @impl true
    def upcast(builder) do
      builder
      |> MigrationBuilder.rename_property(:owner_name, :full_name)
      |> MigrationBuilder.default_value(:account_tier, "standard")
    end

    @impl true
    def downcast(builder) do
      builder
      |> MigrationBuilder.rename_property(:full_name, :owner_name)
    end
  end

  defmodule DuplicateAccountOpenedV2Migration do
    use Cratis.Chronicle.Events.Migration,
      from: {AccountOpenedV1, generation: 1},
      to: {AccountOpened, generation: 2}

    @impl true
    def upcast(builder), do: builder

    @impl true
    def downcast(builder), do: builder
  end

  describe "use Cratis.Chronicle.Events.Migration" do
    test "exposes migration metadata" do
      assert AccountOpenedV2Migration.__chronicle_migration__(:from_module) == AccountOpenedV1
      assert AccountOpenedV2Migration.__chronicle_migration__(:to_module) == AccountOpened
      assert AccountOpenedV2Migration.__chronicle_migration__(:from_generation) == 1
      assert AccountOpenedV2Migration.__chronicle_migration__(:to_generation) == 2
      assert AccountOpenedV2Migration.__chronicle_migration__(:event_type_id) == "account-opened"
    end

    test "raises for non-adjacent generations" do
      assert_raise Cratis.Chronicle.Events.InvalidMigrationGenerationGap, fn ->
        compile_invalid_migration(
          "GapMigration",
          1,
          3,
          "account-opened-gap",
          "account-opened-gap"
        )
      end
    end

    test "raises when event type ids differ" do
      assert_raise ArgumentError,
                   ~r/bridges two different event types.*must have the same ID/s,
                   fn ->
                     compile_invalid_migration(
                       "MismatchedIdsMigration",
                       1,
                       2,
                       "account-opened-a",
                       "account-opened-b"
                     )
                   end
    end
  end

  describe "compiling a migration and its events as separate files" do
    @tag :tmp_dir
    test "compiles when the event modules are still being compiled", %{tmp_dir: tmp_dir} do
      unique = System.unique_integer([:positive])
      root = "Cratis.Chronicle.MigrationTest.Parallel#{unique}"
      sources = Path.join(tmp_dir, "lib")
      output = Path.join(tmp_dir, "ebin")
      File.mkdir_p!(sources)
      File.mkdir_p!(output)

      # The module bodies sleep so that the migration file reaches its before-compile check
      # while the event modules are not yet defined, which is what Mix's parallel compiler
      # can do on a project whose files are ordered migration-first.
      event_source = fn name, generation ->
        """
        defmodule #{root}.#{name} do
          use Cratis.Chronicle.Events.EventType, id: "parallel-#{unique}", generation: #{generation}
          schema do
          end
          Process.sleep(500)
        end
        """
      end

      files = [
        {"a_migration.ex",
         """
         defmodule #{root}.Migration do
           use Cratis.Chronicle.Events.Migration,
             from: {#{root}.AccountOpenedV1, generation: 1},
             to: {#{root}.AccountOpened, generation: 2}

           def upcast(builder), do: builder
           def downcast(builder), do: builder
         end
         """},
        {"b_account_opened_v1.ex", event_source.("AccountOpenedV1", 1)},
        {"c_account_opened.ex", event_source.("AccountOpened", 2)}
      ]

      paths =
        for {name, contents} <- files do
          path = Path.join(sources, name)
          File.write!(path, contents)
          path
        end

      result = Kernel.ParallelCompiler.compile_to_path(paths, output, return_diagnostics: true)

      assert {:ok, modules, _diagnostics} = result
      assert Module.concat(root, "Migration") in modules

      for module <- modules do
        :code.purge(module)
        :code.delete(module)
      end
    end
  end

  describe "Migrators" do
    test "groups migrations by event type id" do
      migrators = Migrators.new([AccountOpenedV2Migration])

      assert Migrators.all(migrators) == [AccountOpenedV2Migration]
      assert Migrators.for_event_type(migrators, AccountOpened) == [AccountOpenedV2Migration]
      assert Migrators.for_event_type(migrators, "account-opened") == [AccountOpenedV2Migration]
      assert Migrators.generations_for(migrators, AccountOpened) == [1, 2]
    end

    test "validate/1 reports more than one migrator bridging the same pair of generations" do
      assert {:error, %Cratis.Chronicle.Events.MultipleMigratorsForSameEventTypeGeneration{}} =
               Migrators.validate([AccountOpenedV2Migration, DuplicateAccountOpenedV2Migration])

      assert :ok = Migrators.validate([AccountOpenedV2Migration])
    end

    test "new/1 does not reject duplicate bridges, as before" do
      assert %Migrators{} =
               Migrators.new([AccountOpenedV2Migration, DuplicateAccountOpenedV2Migration])
    end

    test "materializes migration definitions" do
      definition = Migrators.definition_for(AccountOpenedV2Migration)

      assert definition.from_generation == 1
      assert definition.to_generation == 2

      assert Jason.decode!(definition.upcast_jmes_path) == %{
               "fullName" => %{"$rename" => "ownerName"},
               "accountTier" => %{"$defaultValue" => "standard"}
             }

      assert Jason.decode!(definition.downcast_jmes_path) == %{
               "ownerName" => %{"$rename" => "fullName"}
             }
    end
  end

  describe "Cratis.Chronicle.Artifacts" do
    test "discovers loaded migrations" do
      discovered = Cratis.Chronicle.Artifacts.discover_loaded()
      assert AccountOpenedV2Migration in discovered.migrations
    end
  end

  defp compile_invalid_migration(name, from_generation, to_generation, from_id, to_id) do
    unique = System.unique_integer([:positive])

    Code.compile_string("""
    defmodule Cratis.Chronicle.MigrationTest.#{name}#{unique}.FromEvent do
      use Cratis.Chronicle.Events.EventType, id: #{inspect(from_id)}, generation: #{from_generation}
      schema do
      end
    end

    defmodule Cratis.Chronicle.MigrationTest.#{name}#{unique}.ToEvent do
      use Cratis.Chronicle.Events.EventType, id: #{inspect(to_id)}, generation: #{to_generation}
      schema do
      end
    end

    defmodule Cratis.Chronicle.MigrationTest.#{name}#{unique} do
      use Cratis.Chronicle.Events.Migration,
        from: {Cratis.Chronicle.MigrationTest.#{name}#{unique}.FromEvent, generation: #{from_generation}},
        to: {Cratis.Chronicle.MigrationTest.#{name}#{unique}.ToEvent, generation: #{to_generation}}

      def upcast(builder), do: builder
      def downcast(builder), do: builder
    end
    """)
  end
end
