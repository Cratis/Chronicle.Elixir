# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Captures do
  @moduledoc """
  Idiomatic API for working with Chronicle captures.

  Captures turn data that arrives from outside the event log into events appended to this
  event store. Declare one with `use Cratis.Chronicle.Captures.Capture` (see its moduledoc for the
  DSL) and either register it with `Cratis.Chronicle.Client`'s `captures:` option (or `otp_app:`
  auto-discovery), or call the functions here directly.

  ## Usage

      {:ok, _} = Cratis.Chronicle.Captures.register(MyApp.Captures.InvoiceCapture)
      {:ok, _} = Cratis.Chronicle.Captures.start(MyApp.Captures.InvoiceCapture)
      {:ok, captures} = Cratis.Chronicle.Captures.list()

  ## Options

  Every function accepts:

    * `:client` — the client name (default: `Cratis.Chronicle.Client`)
  """

  alias Bcl.Guid, as: BclGuid
  alias Cratis.Chronicle.Artifacts
  alias Cratis.Chronicle.Captures.CaptureDetails
  alias Cratis.Chronicle.Connections.Connection
  alias Cratis.Chronicle.WireResult

  alias Cratis.Chronicle.Contracts.Captures.{
    CapturedEventsRequest,
    Captures,
    DeleteCaptureRequest,
    GetCapturesRequest,
    SaveCaptureRequest,
    StartCaptureRequest,
    StopCaptureRequest,
    ValidateCaptureDeclarationRequest
  }

  @doc """
  Registers (saves) a capture.

  `capture` is a module using `Cratis.Chronicle.Captures.Capture`. Saving an already-started capture
  fails on the kernel; stop it first.
  """
  @spec register(module(), keyword()) :: {:ok, CaptureDetails.t()} | {:error, term()}
  def register(capture, opts \\ []) when is_atom(capture) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request =
        struct(SaveCaptureRequest,
          EventStore: config.event_store,
          Id: guid_from_string(capture.__chronicle_capture__(:id)),
          Declaration: capture.__chronicle_capture__(:declaration)
        )

      case Captures.Stub.save_capture(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(Captures.Stub, :save_capture)
           ) do
        {:ok, envelope} ->
          with {:ok, response} <- WireResult.unwrap(envelope) do
            save_capture_result(response)
          end

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  defp save_capture_result(response) do
    case Map.get(response, :Capture) do
      nil ->
        messages = response |> Map.get(:Messages, []) |> Enum.map(&Map.get(&1, :Message, ""))
        {:error, {:declaration_rejected, messages}}

      capture ->
        {:ok, CaptureDetails.from_proto(capture)}
    end
  end

  @doc "Starts a capture, identified by its module or its capture id."
  @spec start(module() | String.t(), keyword()) :: :ok | {:error, term()}
  def start(capture, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request =
        struct(StartCaptureRequest,
          EventStore: config.event_store,
          CaptureId: guid_from_string(capture_id(capture))
        )

      case Captures.Stub.start_capture(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(Captures.Stub, :start_capture)
           ) do
        {:ok, envelope} -> with {:ok, _} <- WireResult.unwrap(envelope), do: :ok
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc "Stops a capture, identified by its module or its capture id."
  @spec stop(module() | String.t(), keyword()) :: :ok | {:error, term()}
  def stop(capture, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request =
        struct(StopCaptureRequest,
          EventStore: config.event_store,
          CaptureId: guid_from_string(capture_id(capture))
        )

      case Captures.Stub.stop_capture(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(Captures.Stub, :stop_capture)
           ) do
        {:ok, envelope} -> with {:ok, _} <- WireResult.unwrap(envelope), do: :ok
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc "Deletes a capture, identified by its module or its capture id."
  @spec delete(module() | String.t(), keyword()) :: :ok | {:error, term()}
  def delete(capture, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request =
        struct(DeleteCaptureRequest,
          EventStore: config.event_store,
          CaptureId: guid_from_string(capture_id(capture))
        )

      case Captures.Stub.delete_capture(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(Captures.Stub, :delete_capture)
           ) do
        {:ok, envelope} -> with {:ok, _} <- WireResult.unwrap(envelope), do: :ok
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc "Lists every capture registered for the current event store."
  @spec list(keyword()) :: {:ok, [CaptureDetails.t()]} | {:error, term()}
  def list(opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request = struct(GetCapturesRequest, EventStore: config.event_store)

      case Captures.Stub.get_captures(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(Captures.Stub, :get_captures)
           ) do
        {:ok, envelope} ->
          with {:ok, data} <- WireResult.unwrap(envelope) do
            {:ok, Enum.map(data || [], &CaptureDetails.from_proto/1)}
          end

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Validates a capture declaration against the kernel's CDL compiler, without saving it.

  `capture` is either a module using `Cratis.Chronicle.Captures.Capture` or raw CDL text.
  """
  @spec validate(module() | String.t(), keyword()) :: {:ok, [String.t()]} | {:error, term()}
  def validate(capture, opts \\ []) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request =
        struct(ValidateCaptureDeclarationRequest,
          EventStore: config.event_store,
          Declaration: declaration_text(capture)
        )

      case Captures.Stub.validate_capture_declaration(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(
               Captures.Stub,
               :validate_capture_declaration
             )
           ) do
        {:ok, envelope} ->
          with {:ok, response} <- WireResult.unwrap(envelope) do
            messages = Map.get(response, :Messages, [])
            {:ok, Enum.map(messages || [], &Map.get(&1, :Message, ""))}
          end

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc "Reads the private events a capture has appended, most recent first."
  @spec captured_events(String.t(), keyword()) :: {:ok, [map()]} | {:error, term()}
  def captured_events(capture_name, opts \\ []) when is_binary(capture_name) do
    with {:ok, channel, config} <- resolve_channel(opts) do
      request =
        struct(CapturedEventsRequest,
          EventStore: config.event_store,
          CaptureName: capture_name,
          Namespace: Keyword.get(opts, :namespace, config.namespace),
          MaxEvents: Keyword.get(opts, :max_events, 0)
        )

      case Captures.Stub.captured_events(
             channel,
             request,
             Cratis.Chronicle.Connections.CallDeadline.opts(Captures.Stub, :captured_events)
           ) do
        {:ok, envelope} ->
          with {:ok, data} <- WireResult.unwrap(envelope) do
            {:ok, data || []}
          end

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Registers every discoverable capture.

  Idempotent: skips a capture whose declaration already matches the kernel's. The kernel refuses
  to save a started capture, so one whose declaration changed is stopped first (with a warning),
  then saved. Starts a capture only when it declares `start: true`.
  """
  @spec register_discovered(keyword()) :: :ok | {:error, term()}
  def register_discovered(opts \\ []) do
    modules = capture_modules(opts)

    if Enum.empty?(modules) do
      :ok
    else
      with {:ok, existing} <- list(opts) do
        Enum.reduce_while(modules, :ok, fn module, :ok ->
          case reconcile(module, existing, opts) do
            :ok -> {:cont, :ok}
            {:error, reason} -> {:halt, {:error, reason}}
          end
        end)
      end
    end
  end

  defp reconcile(module, existing, opts) do
    id = module.__chronicle_capture__(:id)
    declaration = module.__chronicle_capture__(:declaration)
    current = Enum.find(existing, &(&1.id == id))
    steps = plan(current, declaration, module.__chronicle_capture__(:start?))

    if :stop in steps and :save in steps do
      require Logger

      Logger.warning(
        "Chronicle capture #{inspect(module)} (#{id}) changed while started on the kernel; " <>
          "stopping it to save the new declaration."
      )
    end

    Enum.reduce_while(steps, :ok, fn step, :ok ->
      case run_step(step, module, opts) do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  @doc false
  # What it takes to make the kernel hold `declaration` for a capture, given the capture it holds now
  # (or `nil`). The kernel refuses to save a started capture, so one whose declaration changed is
  # stopped first; one that already matches is left alone, and only started when it should be running.
  @spec plan(CaptureDetails.t() | nil, String.t(), boolean()) :: [:stop | :save | :start]
  def plan(current, declaration, start?) do
    case current do
      %CaptureDetails{declaration: ^declaration, status: status} ->
        if start? and status != :started, do: [:start], else: []

      %CaptureDetails{status: :started} ->
        [:stop, :save] ++ if(start?, do: [:start], else: [])

      _ ->
        [:save] ++ if(start?, do: [:start], else: [])
    end
  end

  defp run_step(:stop, module, opts), do: stop(module, opts)
  defp run_step(:start, module, opts), do: start(module, opts)
  defp run_step(:save, module, opts), do: with({:ok, _} <- register(module, opts), do: :ok)

  defp capture_id(capture) when is_atom(capture) and not is_nil(capture) do
    if function_exported?(capture, :__chronicle_capture__, 1) do
      capture.__chronicle_capture__(:id)
    else
      raise ArgumentError, "#{inspect(capture)} is not a discoverable Chronicle capture"
    end
  end

  defp capture_id(capture) when is_binary(capture), do: capture

  defp declaration_text(capture) when is_atom(capture) and not is_nil(capture) do
    capture.__chronicle_capture__(:declaration)
  end

  defp declaration_text(capture) when is_binary(capture), do: capture

  defp capture_modules(opts) do
    case Keyword.get(opts, :captures) do
      captures when is_list(captures) and captures != [] ->
        captures

      _ ->
        case configured_client(opts) do
          %{captures: captures} when is_list(captures) and captures != [] -> captures
          _ -> Artifacts.discover_loaded().captures
        end
    end
  end

  defp configured_client(opts) do
    client = Keyword.get(opts, :client, Cratis.Chronicle.Client)
    Cratis.Chronicle.Client.config(client)
  rescue
    _ -> nil
  end

  defp resolve_channel(opts) do
    client = Keyword.get(opts, :client, Cratis.Chronicle.Client)

    case Cratis.Chronicle.Client.config(client) do
      config when is_map(config) ->
        case Connection.channel(config.connection) do
          {:ok, channel} -> {:ok, channel, config}
          error -> error
        end

      _ ->
        {:error, :no_client}
    end
  end

  defp guid_from_string(value) do
    normalized = String.replace(value, "-", "")

    <<part1::binary-size(8), part2::binary-size(4), part3::binary-size(4), part4::binary-size(4),
      part5::binary-size(12)>> = normalized

    bytes =
      reverse_binary(Base.decode16!(part1, case: :mixed)) <>
        reverse_binary(Base.decode16!(part2, case: :mixed)) <>
        reverse_binary(Base.decode16!(part3, case: :mixed)) <>
        Base.decode16!(part4 <> part5, case: :mixed)

    <<lo::little-unsigned-64, hi::little-unsigned-64>> = bytes
    struct(BclGuid, lo: lo, hi: hi)
  end

  defp reverse_binary(binary),
    do: binary |> :binary.bin_to_list() |> Enum.reverse() |> :binary.list_to_bin()
end
