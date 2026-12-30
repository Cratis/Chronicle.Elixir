```elixir
defmodule MyApp.TlsApplication do
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {Cratis.Chronicle.Client,
       connection_string:
         "chronicle://my-server:35000?skipTlsValidation=false&caCertificatePath=/certs/ca.pem",
       event_store: "my-store",
       otp_app: :my_app}
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.TlsSupervisor)
  end
end
```
