# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.Projection do
  @moduledoc """
  Defines a Chronicle declarative projection.

  A declarative projection is a standalone module that defines how events map onto a read model.
  Unlike a model-bound projection, where `define/1` lives in the read model module, it keeps the
  read model a pure data shape and the projection logic in a module of its own.

      defmodule MyApp.Projections.AccountSummary do
        use Cratis.Chronicle.Projections.Projection, model: MyApp.ReadModels.AccountSummary

        @impl true
        def define(projection) do
          projection
          |> from(MyApp.Events.AccountOpened,
            set: [account_id: :event_source_id, balance: :initial_balance]
          )
          |> from(MyApp.Events.FundsDeposited, add: [balance: :amount])
          |> from(MyApp.Events.FundsWithdrawn, subtract: [balance: :amount])
        end
      end

  `define/1` receives an empty `Cratis.Chronicle.Projections.Definition` and returns it with its
  mappings: `from/3`, `join/3`, `removed_with/3`, `removed_with_join/3`, `clear_with/4`,
  `from_every/2`, `no_auto_map/2`, `children/4`, `variant_of/3` and `enters_on/3`, with the
  options described on `Cratis.Chronicle.ReadModels.ReadModel`.

  ## Options

    * `:model` — **(required)** the read model module this projection writes into.
    * `:id` — identifier string for this projection. Derived from the full module name when
      omitted (`MyApp.Projections.AccountSummary` becomes `"my-app-projections-account-summary"`);
      see `Cratis.Chronicle.Ids`. The id keys the projection's position, so pin it when you
      rename or move the module.
    * `:passive` — when `true`, the projection does not actively observe events and
      never writes to a materialized sink; its read model is resolved on demand via
      immediate projection when looked up by id. Defaults to `false`.
    * `:not_rewindable` — the projection cannot be replayed.
    * `:event_sequence` — the event sequence the projection observes. Defaults to `"event-log"`.

  ## Registering with Cratis.Chronicle.Client

      {Cratis.Chronicle.Client,
        ...
        projections: [MyApp.Projections.AccountSummary]}

  Or use `otp_app:` auto-discovery — modules that export `__chronicle_projection__/1`
  are discovered automatically.
  """

  alias Cratis.Chronicle.Projections.Definition

  @doc "How events project into the read model."
  @callback define(Definition.t()) :: Definition.t()

  @doc false
  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @behaviour Cratis.Chronicle.Projections.Projection

      @chronicle_projection_model Keyword.fetch!(opts, :model)
      @chronicle_projection_id Keyword.get_lazy(opts, :id, fn ->
                                 Cratis.Chronicle.Ids.derive(__MODULE__, :projection)
                               end)
      @chronicle_projection_id_source if Keyword.has_key?(opts, :id),
                                        do: :explicit,
                                        else: :derived
      @chronicle_projection_passive Keyword.get(opts, :passive, false)
      @chronicle_projection_rewindable not Keyword.get(opts, :not_rewindable, false)
      @chronicle_projection_event_sequence Keyword.get(opts, :event_sequence, "event-log")

      import Cratis.Chronicle.Projections.Definition,
        except: [new: 1, of: 2, check!: 2]

      @before_compile Cratis.Chronicle.Projections.Projection
      @after_compile Cratis.Chronicle.Projections.Projection
    end
  end

  @doc false
  def __after_compile__(env, _bytecode) do
    model = env.module.__chronicle_projection__(:model)
    Code.ensure_compiled(model)
    Definition.check!(env, model)
  end

  defmacro __before_compile__(_env) do
    quote do
      @doc false
      def __chronicle_projection__(:id), do: @chronicle_projection_id
      def __chronicle_projection__(:id_source), do: @chronicle_projection_id_source
      def __chronicle_projection__(:model), do: @chronicle_projection_model
      def __chronicle_projection__(:passive?), do: @chronicle_projection_passive
      def __chronicle_projection__(:rewindable?), do: @chronicle_projection_rewindable
      def __chronicle_projection__(:event_sequence), do: @chronicle_projection_event_sequence

      def __chronicle_projection__(:definition),
        do:
          Cratis.Chronicle.Projections.Definition.of(
            __MODULE__,
            @chronicle_projection_model
          )

      def __chronicle_projection__(:no_auto_map),
        do:
          Cratis.Chronicle.ReadModels.ReadModel.resolve_no_auto_map(
            __chronicle_projection__(:definition).no_auto_map
          )

      def __chronicle_projection__(key)
          when key in [
                 :from,
                 :join,
                 :removed_with,
                 :removed_with_join,
                 :children,
                 :from_every,
                 :variant_identity,
                 :variant_key,
                 :enters_on
               ],
          do: Map.fetch!(__chronicle_projection__(:definition), key)
    end
  end
end
