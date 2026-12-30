# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Captures.CaptureTest do
  use ExUnit.Case, async: true

  alias Cratis.Chronicle.Captures.{
    MissingAppendCondition,
    MissingCaptureKey,
    MissingCaptureSourceConfiguration
  }

  defmodule InvoiceStatusChanged do
    use Cratis.Chronicle.Events.EventType, id: "ItInvoiceStatusChanged"

    schema do
      field :status, :string
      field :changed_at, :string
    end
  end

  defmodule BillingAddressChanged do
    use Cratis.Chronicle.Events.EventType, id: "ItBillingAddressChanged"

    schema do
      field :street, :string
    end
  end

  defmodule ItemAdded do
    use Cratis.Chronicle.Events.EventType, id: "ItItemAdded"

    schema do
      field :line_number, :integer
    end
  end

  # An append names the event type by its registered id, hyphens included; an id that cannot be
  # written in a declaration is rejected here, at compile time, with a message that says what to do.
  defmodule HyphenatedEvent do
    use Cratis.Chronicle.Events.EventType, id: "it-hyphenated-event"

    schema do
      field :status, :string
    end
  end

  defmodule InvoiceCapture do
    use Cratis.Chronicle.Captures.Capture, name: "InvoiceCapture", start: true

    api_source("InvoicingApi", route: "/invoices", poll: "10m")

    key("id")

    map do
      translate(:status, :status, [{"utkast", "draft"}, {"betalt", "paid"}])
    end

    append InvoiceStatusChanged, when: "status" do
      set(:status, "$.status")
      set(:changed_at, "$context.occurred")
    end

    nested :billing_address do
      map do
        rename(:street, :"billingAddress.street")
      end

      append BillingAddressChanged, when: "street" do
        set(:street, "$.street")
      end
    end

    children :line_items, identified_by: :line_number do
      append ItemAdded, when: :added do
        set(:line_number, "$.lineNumber")
      end
    end
  end

  describe "use Cratis.Chronicle.Captures.Capture" do
    test "exposes a deterministic id by default" do
      assert InvoiceCapture.__chronicle_capture__(:id) ==
               Cratis.Chronicle.Captures.Declaration.deterministic_id(InvoiceCapture)
    end

    test "exposes the configured name" do
      assert InvoiceCapture.__chronicle_capture__(:name) == "InvoiceCapture"
    end

    test "exposes start?" do
      assert InvoiceCapture.__chronicle_capture__(:start?) == true
    end

    test "compiles the full declaration" do
      assert InvoiceCapture.__chronicle_capture__(:declaration) == """
             capture InvoiceCapture
               source api
                 api InvoicingApi
                 route /invoices
                 poll 10m
               key id
               map
                 status = status translate
                   "utkast" => "draft"
                   "betalt" => "paid"
               append ItInvoiceStatusChanged
                 when status
                 status = $.status
                 changedAt = $context.occurred
               nested billing_address
                 map
                   street = billingAddress.street
                 append ItBillingAddressChanged
                   when street
                   street = $.street
               children line_items identified by line_number
                 append ItItemAdded
                   when added
                   lineNumber = $.lineNumber
             """
    end
  end

  describe "an explicit id and omitted name" do
    defmodule Unnamed do
      use Cratis.Chronicle.Captures.Capture, id: "11111111-1111-5111-8111-111111111111"
      webhook_source("/unnamed")
      key("id")

      append InvoiceStatusChanged, when: :added do
        set(:status, "$.status")
      end
    end

    test "uses the explicit id" do
      assert Unnamed.__chronicle_capture__(:id) == "11111111-1111-5111-8111-111111111111"
    end

    test "defaults the name to the module's last segment" do
      assert Unnamed.__chronicle_capture__(:name) == "Unnamed"
    end

    test "defaults start? to false" do
      assert Unnamed.__chronicle_capture__(:start?) == false
    end
  end

  describe "an events source" do
    defmodule EventsCapture do
      use Cratis.Chronicle.Captures.Capture, name: "EventsCapture"
      events_source([InvoiceStatusChanged, BillingAddressChanged])
      key("$eventSourceId")

      append ItemAdded, when: :added do
        set(:line_number, "$.lineNumber")
      end
    end

    test "resolves each event module to its registered event type id" do
      assert EventsCapture.__chronicle_capture__(:declaration) =~ "from ItInvoiceStatusChanged"

      assert EventsCapture.__chronicle_capture__(:declaration) =~
               "from ItBillingAddressChanged"
    end
  end

  describe "compile errors" do
    test "a capture without a source raises MissingCaptureSourceConfiguration" do
      assert_raise MissingCaptureSourceConfiguration, ~r/must declare a source/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Captures.CaptureTest.NoSource do
          use Cratis.Chronicle.Captures.Capture, name: "NoSource"
          key "id"
        end
        """)
      end
    end

    test "a paged api source compiles to its response, paging and pages" do
      [{module, _}] =
        Code.compile_string("""
        defmodule Cratis.Chronicle.Captures.CaptureTest.PagedCapture do
          use Cratis.Chronicle.Captures.Capture, name: "PagedCapture"

          api_source "InvoicingApi",
            route: "/invoices",
            poll: "10m",
            response: "data.items",
            paging: {:url, "paging.next"},
            pages: 5

          key "id"
        end
        """)

      declaration = module.__chronicle_capture__(:declaration)
      assert declaration =~ "    response data.items\n    paging url paging.next\n    pages 5\n"
    end

    test "a malformed paging raises when the module compiles" do
      assert_raise ArgumentError, ~r/:paging/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Captures.CaptureTest.BadPaging do
          use Cratis.Chronicle.Captures.Capture, name: "BadPaging"
          api_source "Api", paging: :sideways
          key "id"
        end
        """)
      end
    end

    test "a capture with two sources raises MissingCaptureSourceConfiguration" do
      assert_raise MissingCaptureSourceConfiguration, ~r/declares 2 sources/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Captures.CaptureTest.DuplicateSource do
          use Cratis.Chronicle.Captures.Capture, name: "DuplicateSource"
          api_source "Api"
          webhook_source "/hook"
          key "id"
        end
        """)
      end
    end

    test "a capture without a key raises MissingCaptureKey" do
      assert_raise MissingCaptureKey, ~r/must declare a key/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Captures.CaptureTest.NoKey do
          use Cratis.Chronicle.Captures.Capture, name: "NoKey"
          webhook_source "/hook"
        end
        """)
      end
    end

    test "an append without when: raises MissingAppendCondition" do
      assert_raise MissingAppendCondition, ~r/missing a `when:` option/, fn ->
        Code.compile_string("""
        defmodule Cratis.Chronicle.Captures.CaptureTest.NoWhen do
          use Cratis.Chronicle.Captures.Capture, name: "NoWhen"
          webhook_source "/hook"
          key "id"

          append Cratis.Chronicle.Captures.CaptureTest.InvoiceStatusChanged do
            set :status, "$.status"
          end
        end
        """)
      end
    end

    test "set targeting a field that is not on the event struct raises TargetPropertyMustBeAProperty" do
      assert_raise Cratis.Chronicle.Captures.TargetPropertyMustBeAProperty,
                   ~r/must point to a property/,
                   fn ->
                     Code.compile_string("""
                     defmodule Cratis.Chronicle.Captures.CaptureTest.BadTarget do
                       use Cratis.Chronicle.Captures.Capture, name: "BadTarget"
                       webhook_source "/hook"
                       key "id"

                       append Cratis.Chronicle.Captures.CaptureTest.InvoiceStatusChanged, when: :added do
                         set :not_a_real_field, "$.status"
                       end
                     end
                     """)
                   end
    end

    test "appending a hyphenated event type id writes it as registered" do
      Code.compile_string("""
      defmodule Cratis.Chronicle.Captures.CaptureTest.HyphenatedAppend do
        use Cratis.Chronicle.Captures.Capture, name: "HyphenatedAppend"
        webhook_source "/hook"
        key "id"

        append Cratis.Chronicle.Captures.CaptureTest.HyphenatedEvent, when: :added do
          set :status, "$.status"
        end
      end
      """)

      assert apply(
               Cratis.Chronicle.Captures.CaptureTest.HyphenatedAppend,
               :__chronicle_capture__,
               [:declaration]
             ) =~
               "append it-hyphenated-event\n"
    end

    for id <- ["bad-", "-bad", "bad--id", "bad.id", "1bad"] do
      test "appending the event type id #{inspect(id)} raises ArgumentError" do
        id = unquote(id)

        module =
          Module.concat(
            Cratis.Chronicle.Captures.CaptureTest,
            "Bad#{System.unique_integer([:positive])}"
          )

        Code.compile_string("""
        defmodule #{inspect(module)}.Event do
          use Cratis.Chronicle.Events.EventType, id: #{inspect(id)}
          schema do
            field :status, :string
          end
        end
        """)

        assert_raise ArgumentError, ~r/cannot be an append target/, fn ->
          Code.compile_string("""
          defmodule #{inspect(module)} do
            use Cratis.Chronicle.Captures.Capture, name: "Bad"
            webhook_source "/hook"
            key "id"

            append #{inspect(module)}.Event, when: :added do
              set :status, "$.status"
            end
          end
          """)
        end
      end
    end

    test "an events_source accepts a lowercase or hyphenated event type id (from is unrestricted)" do
      Code.compile_string("""
      defmodule Cratis.Chronicle.Captures.CaptureTest.HyphenatedEventsSource do
        use Cratis.Chronicle.Captures.Capture, name: "HyphenatedEventsSource"
        events_source [Cratis.Chronicle.Captures.CaptureTest.HyphenatedEvent]
        key "$eventSourceId"

        append Cratis.Chronicle.Captures.CaptureTest.ItemAdded, when: :added do
          set :line_number, "$.lineNumber"
        end
      end
      """)

      assert apply(
               Cratis.Chronicle.Captures.CaptureTest.HyphenatedEventsSource,
               :__chronicle_capture__,
               [
                 :declaration
               ]
             ) =~ "from it-hyphenated-event"
    end
  end
end
