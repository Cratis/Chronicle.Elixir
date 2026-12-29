# Integration specs need a real kernel (docker-compose.integration.yml starts one on localhost:35000).
# CHRONICLE_INTEGRATION_CONNECTION_STRING names it; without it the specs default to that local kernel when
# something is listening there, and CI (CI=true) always runs them, so a missing kernel fails instead of
# silently skipping the suite.
default_connection_string =
  "chronicle://chronicle-dev-client:chronicle-dev-secret@localhost:35000?skipTlsValidation=true"

kernel_reachable? =
  case :gen_tcp.connect(~c"localhost", 35_000, [], 500) do
    {:ok, socket} ->
      :gen_tcp.close(socket)
      true

    {:error, _} ->
      false
  end

if System.get_env("CHRONICLE_INTEGRATION_CONNECTION_STRING") == nil and
     (kernel_reachable? or System.get_env("CI") == "true") do
  System.put_env("CHRONICLE_INTEGRATION_CONNECTION_STRING", default_connection_string)
end

exclude =
  if System.get_env("CHRONICLE_INTEGRATION_CONNECTION_STRING"), do: [], else: [integration: true]

# A loaded machine (CI, or a developer's with other work on it) can take well over the default 100 ms to deliver a message another process
# sends; waiting for one costs nothing when it arrives, so give it a second before calling it missing.
ExUnit.start(exclude: exclude, assert_receive_timeout: 1_000)
Code.require_file("support/append_wire_helper.exs", __DIR__)
Code.require_file("support/graph_fixtures.exs", __DIR__)
Code.require_file("support/graph_definition_snapshot.exs", __DIR__)
Code.require_file("support/graph_view_fixtures.exs", __DIR__)
Code.require_file("support/imports_fake_kernel.exs", __DIR__)
Code.require_file("support/http_external_service.exs", __DIR__)
