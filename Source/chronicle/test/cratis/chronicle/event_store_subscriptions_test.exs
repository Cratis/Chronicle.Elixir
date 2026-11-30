# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.EventStoreSubscriptionsTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.EventStoreSubscriptions.{Definition, DefinitionBuilder}

  defmodule AccountOpened do
    use Cratis.Chronicle.Events.EventType, id: "account-opened", generation: 2

    schema do
      field :account_id, :string, default: nil
    end
  end

  defmodule FundsDeposited do
    use Cratis.Chronicle.Events.EventType, id: "funds-deposited"

    schema do
      field :account_id, :string, default: nil
      field :amount, :string, default: nil
    end
  end

  defmodule DefaultAccountEvents do
    use Cratis.Chronicle.EventStoreSubscriptions.Subscription,
      source_event_store: "default"

    alias Cratis.Chronicle.EventStoreSubscriptions.DefinitionBuilder

    @impl true
    def define(builder) do
      builder
      |> DefinitionBuilder.with_event_type(AccountOpened)
      |> DefinitionBuilder.with_event_type(FundsDeposited)
    end
  end

  defmodule CustomSubscription do
    use Cratis.Chronicle.EventStoreSubscriptions.Subscription,
      id: "custom-subscription",
      source_event_store: "legacy"
  end

  describe "DefinitionBuilder" do
    test "uses explicitly configured event types" do
      definition =
        DefinitionBuilder.new([AccountOpened])
        |> DefinitionBuilder.with_event_type(FundsDeposited)
        |> DefinitionBuilder.build("deposit-events", "default")

      assert definition.id == "deposit-events"
      assert definition.source_event_store == "default"

      assert Enum.map(definition.event_types, & &1.id) == ["funds-deposited"]
    end

    test "falls back to registered event types when none are selected" do
      definition =
        DefinitionBuilder.new([AccountOpened, FundsDeposited])
        |> DefinitionBuilder.build("all-events", "default")

      assert Enum.map(definition.event_types, & &1.id) == ["account-opened", "funds-deposited"]
    end
  end

  describe "use Cratis.Chronicle.EventStoreSubscriptions.Subscription" do
    test "derives a kebab-case id from the full module name" do
      assert DefaultAccountEvents.__chronicle_event_store_subscription__(:id) ==
               "cratis-chronicle-event-store-subscriptions-test-default-account-events"
    end

    test "exposes the source event store" do
      assert DefaultAccountEvents.__chronicle_event_store_subscription__(:source_event_store) ==
               "default"
    end

    test "supports explicit id" do
      assert CustomSubscription.__chronicle_event_store_subscription__(:id) ==
               "custom-subscription"
    end

    test "artifacts discovery includes event store subscriptions" do
      discovered = Cratis.Chronicle.Artifacts.discover_loaded()
      assert DefaultAccountEvents in discovered.event_store_subscriptions
      assert CustomSubscription in discovered.event_store_subscriptions
    end
  end

  describe "Definition.from_proto/1" do
    test "round-trips a definition through to_proto/1, as used by get_all/1" do
      definition =
        DefinitionBuilder.new([AccountOpened, FundsDeposited])
        |> DefinitionBuilder.build("all-events", "default")

      assert Definition.from_proto(Definition.to_proto(definition)) == definition
    end
  end
end
