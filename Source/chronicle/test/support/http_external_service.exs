# Copyright (c) Cratis. All rights reserved.
# Licensed under the MIT license. See LICENSE file in the project root for full license information.

defmodule Cratis.Chronicle.Testing.HttpExternalService do
  @moduledoc """
  A small HTTP/1.1 server that plays the external service a read model is stored in.

  It listens on every interface, so a kernel in a Docker container reaches it as
  `host.docker.internal:<port>` (see `docker-compose.integration.yml`). It keeps one JSON document
  per path, answers `PUT`/`POST` by storing the body, `GET` by returning it (404 when there is none) and
  `DELETE` by dropping it, and records every request so a spec can assert what the kernel sent.
  """

  use GenServer

  @type request :: %{
          method: String.t(),
          path: String.t(),
          headers: %{String.t() => String.t()},
          body: String.t()
        }

  @doc "Starts the server on a free port, unlinked from the caller; use `stop/1` to stop it."
  @spec start() :: {:ok, pid()}
  def start, do: GenServer.start(__MODULE__, nil)

  @doc "Stops the server."
  def stop(server), do: GenServer.stop(server)

  @doc "The port the server listens on."
  @spec port(pid()) :: :inet.port_number()
  def port(server), do: GenServer.call(server, :port)

  @doc "The address the kernel (in a container) reaches the server at."
  @spec kernel_url(pid()) :: String.t()
  def kernel_url(server), do: "http://#{kernel_host()}:#{port(server)}"

  @doc "The host a kernel uses to reach this machine: `CHRONICLE_INTEGRATION_HOST_ADDRESS` or `host.docker.internal`."
  def kernel_host,
    do: System.get_env("CHRONICLE_INTEGRATION_HOST_ADDRESS", "host.docker.internal")

  @doc "Every request received so far, oldest first."
  @spec requests(pid()) :: [request()]
  def requests(server), do: GenServer.call(server, :requests)

  @doc "The stored documents by path."
  @spec documents(pid()) :: %{String.t() => String.t()}
  def documents(server), do: GenServer.call(server, :documents)

  @impl true
  def init(_) do
    {:ok, listener} =
      :gen_tcp.listen(0, [
        :binary,
        active: false,
        reuseaddr: true,
        packet: :http_bin,
        ip: {0, 0, 0, 0}
      ])

    {:ok, port} = :inet.port(listener)
    server = self()
    acceptor = spawn_link(fn -> accept(listener, server) end)

    {:ok, %{listener: listener, port: port, acceptor: acceptor, requests: [], documents: %{}}}
  end

  @impl true
  def handle_call(:port, _from, state), do: {:reply, state.port, state}
  def handle_call(:requests, _from, state), do: {:reply, Enum.reverse(state.requests), state}
  def handle_call(:documents, _from, state), do: {:reply, state.documents, state}

  def handle_call({:handle, request}, _from, state) do
    state = %{state | requests: [request | state.requests]}
    {response, documents} = respond(request, state.documents)
    {:reply, response, %{state | documents: documents}}
  end

  @impl true
  def terminate(_reason, state), do: :gen_tcp.close(state.listener)

  defp respond(%{method: method, path: path, body: body}, documents)
       when method in ["PUT", "POST"],
       do: {{200, body}, Map.put(documents, path, body)}

  defp respond(%{method: "GET", path: path}, documents) do
    case Map.fetch(documents, path) do
      {:ok, body} -> {{200, body}, documents}
      :error -> {{404, ""}, documents}
    end
  end

  defp respond(%{method: "DELETE", path: path}, documents),
    do: {{204, ""}, Map.delete(documents, path)}

  defp respond(_request, documents), do: {{405, ""}, documents}

  defp accept(listener, server) do
    case :gen_tcp.accept(listener) do
      {:ok, socket} ->
        {:ok, pid} = Task.start(fn -> serve(socket, server) end)
        :gen_tcp.controlling_process(socket, pid)
        accept(listener, server)

      {:error, _} ->
        :ok
    end
  end

  # Keep-alive: serve requests on the connection until the peer closes it.
  defp serve(socket, server) do
    case read_request(socket) do
      {:ok, request} ->
        {status, body} = GenServer.call(server, {:handle, request})
        :ok = :gen_tcp.send(socket, response(status, body))
        :inet.setopts(socket, packet: :http_bin)
        serve(socket, server)

      _ ->
        :gen_tcp.close(socket)
    end
  end

  defp read_request(socket) do
    with {:ok, {:http_request, method, {:abs_path, path}, _version}} <-
           :gen_tcp.recv(socket, 0, 30_000),
         {:ok, headers} <- read_headers(socket, %{}) do
      :inet.setopts(socket, packet: :raw)
      length = headers |> Map.get("content-length", "0") |> String.to_integer()

      body =
        if length == 0 do
          ""
        else
          {:ok, data} = :gen_tcp.recv(socket, length, 30_000)
          data
        end

      {:ok,
       %{method: to_string(method), path: URI.parse(path).path, headers: headers, body: body}}
    end
  end

  defp read_headers(socket, headers) do
    case :gen_tcp.recv(socket, 0, 30_000) do
      {:ok, {:http_header, _, name, _, value}} ->
        read_headers(socket, Map.put(headers, name |> to_string() |> String.downcase(), value))

      {:ok, :http_eoh} ->
        {:ok, headers}

      other ->
        other
    end
  end

  defp response(status, body) do
    reason =
      %{200 => "OK", 204 => "No Content", 404 => "Not Found", 405 => "Method Not Allowed"}[status]

    [
      "HTTP/1.1 #{status} #{reason}\r\n",
      "content-type: application/json\r\n",
      "content-length: #{byte_size(body)}\r\n\r\n",
      body
    ]
  end
end
