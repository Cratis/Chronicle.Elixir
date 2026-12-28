# Integration specs need a real kernel; opt in with CHRONICLE_INTEGRATION_CONNECTION_STRING.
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
