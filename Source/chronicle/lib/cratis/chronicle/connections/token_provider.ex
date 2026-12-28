# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Connections.TokenProvider do
  @moduledoc false

  # Owns the OAuth2 access token for a connection so it can be attached to
  # every RPC individually instead of being baked into the channel at dial
  # time. A channel-level token silently expires an hour in and takes the
  # whole session down with it; a per-call token is refreshed ahead of expiry
  # and never invalidates the channel.
  #
  # The token is fetched lazily on the first request and refreshed on demand
  # once it enters the refresh margin. RPCs flow continuously (the session
  # answers a keepalive every second), so on-demand refresh is proactive in
  # practice: the token is renewed within a second of entering the margin,
  # long before it expires. Fetch failures fall back to the cached token
  # while it is still valid, and retries are throttled so an auth outage
  # does not turn every RPC into a fetch attempt.

  use GenServer

  require Logger

  alias Cratis.Chronicle.Connections.{Auth, ConnectionString, CredentialRegistry, Status}

  # Refresh once the token has less than this many milliseconds left.
  @refresh_margin 60_000
  # Minimum pause between failed fetch attempts.
  @failed_fetch_retry_delay 5_000
  # How long one fetch may take. The provider answers every RPC's header request, so a token endpoint that never answers (the TCP connect
  # alone can take half a minute) must not hold them all.
  @fetch_timeout 12_000
  # How long a caller waits for its headers: a fetch, and a little over.
  @call_timeout @fetch_timeout + 3_000
  # Assumed lifetime when the token response carries no expires_in.
  @default_expires_in 3_600

  @typedoc "Fetches a token. Replaceable in tests."
  @type fetch_fun ::
          (ConnectionString.t() ->
             {:ok, {String.t(), non_neg_integer() | nil}} | {:error, term()})

  @doc """
  Starts a token provider for the given connection string.

  ## Options

    * `:connection_string` — the `Cratis.Chronicle.Connections.ConnectionString` whose
      credentials and authority to fetch tokens with (required).
    * `:fetch_fun` — test-only seam replacing the OAuth2 token fetch.
    * `:fetch_timeout` — milliseconds one fetch may take (default `12_000`).
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts)
  end

  @doc """
  Returns the authorization headers for the next RPC.

  `%{"authorization" => "Bearer ..."}` with a token that is fresh (refreshed
  ahead of expiry when needed), or `%{}` when no token can be obtained — the
  RPC then fails with the server's auth rejection and the session machinery
  handles recovery.
  """
  @spec authorization_headers(GenServer.server()) :: %{optional(String.t()) => String.t()}
  def authorization_headers(provider) do
    GenServer.call(provider, :authorization_headers, @call_timeout)
  catch
    # No headers rather than an RPC that crashes its caller: the kernel's rejection is handled by the session, a dead provider is not.
    :exit, {reason, _call} when reason in [:timeout, :noproc, :normal, :shutdown] -> %{}
  end

  @doc """
  Forgets the cached token so the next call fetches a fresh one.

  For when the kernel rejected the token as unauthenticated - for example because it restarted
  with new signing keys - and for every reconnect: a token that was valid for the previous
  session proves nothing about the next. Without this the client keeps presenting the rejected
  token until it expires, up to an hour.
  """
  @spec invalidate(GenServer.server() | nil) :: :ok
  def invalidate(nil), do: :ok
  def invalidate(provider), do: GenServer.cast(provider, :invalidate)

  @impl true
  def init(opts) do
    state = %{
      connection_string: Keyword.fetch!(opts, :connection_string),
      fetch_fun:
        Keyword.get(opts, :fetch_fun, fn connection_string ->
          default_fetch(
            connection_string,
            Keyword.get(opts, :client_certificate, []),
            Keyword.get(opts, :certificate_authorities)
          )
        end),
      fetch_timeout: Keyword.get(opts, :fetch_timeout, @fetch_timeout),
      token: nil,
      expires_at: nil,
      last_failed_fetch: nil
    }

    {:ok, state}
  end

  @impl true
  def format_status(%{state: _state} = status) do
    Status.redact(status, connection_string: :redacted, fetch_fun: :redacted, token: :redacted)
  end

  @impl true
  def handle_call(:authorization_headers, _from, state) do
    state = ensure_fresh_token(state)

    case state.token do
      nil -> {:reply, %{}, state}
      token -> {:reply, %{"authorization" => "Bearer #{token}"}, state}
    end
  end

  # Without a catch-all, the default FunctionClauseError stack frame includes
  # the entire live state and cached bearer token outside format_status/1.
  def handle_call(_request, _from, _state) do
    raise FunctionClauseError, module: __MODULE__, function: :handle_call, arity: 3
  end

  @impl true
  def handle_cast(:invalidate, state) do
    {:noreply, %{state | token: nil, expires_at: nil, last_failed_fetch: nil}}
  end

  def handle_cast(_message, _state) do
    raise FunctionClauseError, module: __MODULE__, function: :handle_cast, arity: 2
  end

  defp ensure_fresh_token(state) do
    cond do
      fresh?(state) -> state
      throttled?(state) -> state
      true -> fetch(state)
    end
  end

  defp fresh?(%{token: nil}), do: false
  defp fresh?(%{expires_at: expires_at}), do: expires_at - now_ms() > @refresh_margin

  defp throttled?(%{last_failed_fetch: nil}), do: false

  defp throttled?(%{last_failed_fetch: last_failed_fetch}) do
    now_ms() - last_failed_fetch < @failed_fetch_retry_delay
  end

  defp fetch(state) do
    case fetch_bounded(state) do
      {:ok, {token, expires_in}} ->
        CredentialRegistry.remember(token)
        lifetime = (expires_in || @default_expires_in) * 1_000
        %{state | token: token, expires_at: now_ms() + lifetime, last_failed_fetch: nil}

      {:error, reason} ->
        Logger.warning("Failed to fetch OAuth2 token: #{inspect(reason)}")
        # Keep serving the cached token while it is still actually valid —
        # only the refresh margin has been crossed, not the expiry.
        state = %{state | last_failed_fetch: now_ms()}

        if state.token && state.expires_at > now_ms() do
          state
        else
          %{state | token: nil, expires_at: nil}
        end
    end
  end

  # The fetch runs in its own process so one that hangs, or raises, is an error like any other instead of a stuck or crashed provider.
  defp fetch_bounded(state) do
    fetch_fun = state.fetch_fun
    connection_string = state.connection_string

    task =
      Task.async(fn ->
        try do
          fetch_fun.(connection_string)
        rescue
          exception -> {:error, {:exception, exception.__struct__}}
        end
      end)

    case Task.yield(task, state.fetch_timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, reason} -> {:error, {:fetch_crashed, reason}}
      nil -> {:error, :fetch_timeout}
    end
  end

  defp default_fetch(connection_string, client_certificate, certificate_authorities) do
    address = ConnectionString.server_address(connection_string)

    # Chronicle serves OAuth on the same port as the gRPC connection, on the
    # first configured host. Use explicit auth_port only when the caller
    # configured a distinct OAuth authority.
    port = connection_string.auth_port || address.port

    Auth.fetch_token_with_expiry(
      address.host,
      port,
      connection_string.username,
      connection_string.password,
      connection_string.disable_tls,
      connection_string.skip_tls_validation,
      with_trust(client_certificate, certificate_authorities)
    )
  end

  defp with_trust(client_certificate, nil), do: client_certificate

  defp with_trust(client_certificate, cacerts),
    do: Keyword.put(client_certificate, :cacerts, cacerts)

  defp now_ms, do: System.monotonic_time(:millisecond)
end
