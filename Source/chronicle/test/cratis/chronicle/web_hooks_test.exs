# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.WebHooksTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.WebHooks.{Definition, DefinitionBuilder, Webhook}

  defmodule AccountOpened do
    use Cratis.Chronicle.Events.EventType, id: "account-opened-v1"

    schema do
      field :account_id, :string, default: nil
    end
  end

  defmodule FundsDeposited do
    use Cratis.Chronicle.Events.EventType, id: "funds-deposited-v1"

    schema do
      field :account_id, :string, default: nil
      field :amount, :string, default: nil
    end
  end

  defmodule AccountEventsWebhook do
    use Webhook,
      id: "account-events",
      target_url: "https://example.com/chronicle/webhooks",
      event_sequence_id: "event-log"

    @impl true
    def define(builder) do
      builder
      |> DefinitionBuilder.with_event_type(AccountOpened)
      |> DefinitionBuilder.with_event_type(FundsDeposited)
      |> DefinitionBuilder.with_header("x-source", "chronicle-elixir")
      |> DefinitionBuilder.not_replayable()
    end
  end

  describe "use Cratis.Chronicle.WebHooks.Webhook" do
    test "exposes discoverable metadata" do
      assert AccountEventsWebhook.__chronicle_webhook__(:id) == "account-events"

      assert AccountEventsWebhook.__chronicle_webhook__(:target_url) ==
               "https://example.com/chronicle/webhooks"

      assert AccountEventsWebhook.__chronicle_webhook__(:event_sequence_id) == "event-log"
    end
  end

  describe "DefinitionBuilder.build/3" do
    test "uses explicitly configured event types" do
      definition =
        [AccountOpened, FundsDeposited]
        |> DefinitionBuilder.new()
        |> AccountEventsWebhook.define()
        |> DefinitionBuilder.build("account-events", "https://example.com/chronicle/webhooks")

      assert definition.id == "account-events"
      assert definition.event_sequence_id == "event-log"
      assert definition.replayable? == false
      assert definition.active? == true
      assert definition.target.url == "https://example.com/chronicle/webhooks"
      assert definition.target.headers == %{"x-source" => "chronicle-elixir"}

      assert Enum.map(definition.event_types, & &1.id) == [
               "account-opened-v1",
               "funds-deposited-v1"
             ]
    end

    test "falls back to all registered event types when none are selected" do
      definition =
        [AccountOpened, FundsDeposited]
        |> DefinitionBuilder.new()
        |> DefinitionBuilder.build("all-events", "https://example.com/all")

      assert Enum.map(definition.event_types, & &1.id) == [
               "account-opened-v1",
               "funds-deposited-v1"
             ]
    end
  end

  describe "Definition.to_proto/1 OAuth scope" do
    defp oauth_proto(builder) do
      proto =
        builder
        |> DefinitionBuilder.build("webhook", "https://example.com")
        |> Definition.to_proto()

      proto."Target"."Authorization"."Value2"
    end

    test "forwards the scope when given" do
      oauth =
        DefinitionBuilder.new()
        |> DefinitionBuilder.with_oauth("https://auth", "id", "secret", "read write")
        |> oauth_proto()

      assert oauth."Scope" == "read write"
      assert oauth."ClientId" == "id"
    end

    test "leaves the scope empty when omitted" do
      oauth =
        DefinitionBuilder.new()
        |> DefinitionBuilder.with_oauth("https://auth", "id", "secret")
        |> oauth_proto()

      assert oauth."Scope" == ""
    end
  end

  describe "Definition.to_proto/1" do
    test "sends IsNotReplayable alongside IsReplayable when not replayable" do
      proto =
        %Definition{id: "webhook", replayable?: false}
        |> Definition.to_proto()

      assert proto."IsReplayable" == false
      assert proto."IsNotReplayable" == true
    end

    test "sends IsInactive alongside IsActive when not active" do
      proto =
        %Definition{id: "webhook", active?: false}
        |> Definition.to_proto()

      assert proto."IsActive" == false
      assert proto."IsInactive" == true
    end

    test "leaves both companion fields false by default" do
      proto = Definition.to_proto(%Definition{id: "webhook"})

      assert proto."IsReplayable" == true
      assert proto."IsActive" == true
      assert proto."IsNotReplayable" == false
      assert proto."IsInactive" == false
    end
  end

  describe "Cratis.Chronicle.Artifacts.discover_loaded/0" do
    test "includes discoverable webhooks" do
      assert AccountEventsWebhook in Cratis.Chronicle.Artifacts.discover_loaded().webhooks
    end
  end
end
