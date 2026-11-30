# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Projections.GlobalHandler do
  @moduledoc """
  Defines a mapping shared across every read model variant of a given identity, without
  repeating it on each variant module.

  A global handler is never registered as a projection on its own. Its `from/3` mappings are
  merged into every read model or declarative projection whose `variant_of/3` names the same
  identity, before that variant's own non-entering events are reclassified into update-only
  joins - so a shared mapping for a non-entering event is turned into an update-only join
  exactly like a mapping declared directly on the variant.

  ## Quick Example

      defmodule MyApp.Projections.WorkItemTitleHandler do
        use Cratis.Chronicle.Projections.GlobalHandler, identity: MyApp.ReadModels.WorkItem

        @impl true
        def define(handler) do
          handler |> from(MyApp.Events.TitleChanged, set: [title: :title])
        end
      end

  A mapping that targets a member some variant lacks is a declaration error
  (`Cratis.Chronicle.Projections.GlobalHandlerPropertyNotOnVariant`), raised at registration time -
  not a silently skipped mapping.

  ## Registering with Cratis.Chronicle.Client

      {Cratis.Chronicle.Client,
        ...
        global_handlers: [MyApp.Projections.WorkItemTitleHandler]}

  Or use `otp_app:` auto-discovery - modules that export `__chronicle_global_handler__/1` are
  discovered automatically.
  """

  alias Cratis.Chronicle.Projections.Definition

  @doc "The mappings shared by every variant of the identity. Only `from/3` is used."
  @callback define(Definition.t()) :: Definition.t()

  @doc false
  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @behaviour Cratis.Chronicle.Projections.GlobalHandler

      @chronicle_global_handler_identity Keyword.fetch!(opts, :identity)

      import Cratis.Chronicle.Projections.Definition, only: [from: 2, from: 3]

      @before_compile Cratis.Chronicle.Projections.GlobalHandler
      @after_compile Cratis.Chronicle.Projections.GlobalHandler
    end
  end

  @doc false
  def __after_compile__(env, _bytecode), do: Definition.check!(env, nil)

  defmacro __before_compile__(_env) do
    quote do
      @doc false
      def __chronicle_global_handler__(:identity), do: @chronicle_global_handler_identity

      def __chronicle_global_handler__(:from),
        do: Cratis.Chronicle.Projections.Definition.of(__MODULE__, nil).from
    end
  end
end
