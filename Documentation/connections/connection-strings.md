---
title: Connection strings
description: The chronicle:// and chronicle+srv:// URL formats, authentication modes, TLS options, and Cratis.Chronicle.Client overrides for the Elixir client.
---

Use a connection string to choose the kernel, authentication and TLS settings for your client. The URL holds the host, port, credentials and options in one value you can keep in an environment variable. Choose credentials for the target kernel and configure server trust before using it outside development.

```text
chronicle://[client-id:client-secret@]host[:port][,host[:port]...][?option=value&...]
chronicle+srv://service-name[?option=value&...]
```

Pass it to `Cratis.Chronicle.Client` as `connection_string:`, either as a string or as a `Cratis.Chronicle.Connections.ConnectionString` struct. When you pass none, the client uses `chronicle://localhost:35000`, which has no credentials.

## Authentication

The client supports two authentication modes, chosen by what the connection string contains.

**Client credentials** go in the URL userinfo. The client exchanges them for an OAuth access token at the kernel's `/connect/token` endpoint, attaches the token to every call, and refreshes it before it expires:

```text
chronicle://client-id:client-secret@chronicle.example.com:35000
```

**An API key** goes in the `apiKey` query parameter and is sent as an `api-key` header on every call. When a connection string has both, the API key wins:

```text
chronicle://chronicle.example.com:35000?apiKey=your-api-key
```

With neither, the client connects without authentication. grpc 1.x retains channel and per-call headers in its response-process state, so moving authentication into a per-call interceptor alone does not keep secrets out of an OTP crash report. The client installs a primary Logger filter that removes the API key, the bearer token and the header-bearing gRPC and Mint state from the crash reports of those dependency processes (see [Keep credentials out of crash reports](crash-reports.md)). It does not cover application logging, custom gRPC connections, or other processes that inspect or print credentials. Keep connection strings and request metadata out of logs, and restrict access to production logs.

The Elixir client does **not** substitute Chronicle's development credentials the way the .NET client does. A development kernel that requires authentication accepts the connection but never lets the client finish registering, so spell the development credentials out locally:

```text
chronicle://chronicle-dev-client:chronicle-dev-secret@localhost:35000
```

`Cratis.Chronicle.Connections.ConnectionString.development/0` returns the same value as a struct. These credentials are well known and only meaningful to a kernel configured to accept them; never configure a shared or production kernel with them.

URL-encode reserved characters in a client id or secret, such as `@`, `:` and `/`. The client decodes both as form-encoded values, so a literal `+` must be written as `%2B`, or it becomes a space.

## Options

| Option | Default | Purpose |
|--------|---------|---------|
| `apiKey` | none | API key sent with every call. Takes precedence over client credentials. |
| `auth` | none | Set to `none` to skip authentication altogether. It beats any client credentials or API key in the same connection string, so credentials left in shared configuration cannot quietly switch authentication back on. |
| `skipTlsValidation` | `true` | Whether to skip validating the server's certificate chain. Set `false` to validate against the operating system's trust store. Applies to the gRPC channel and the token request. |
| `disableTls` | `false` | Connect over plain HTTP/2. The kernel requires TLS on its port, so only use this behind a proxy that terminates TLS for you. |
| `loadBalancer` | `least-connections` | How to pick among several hosts or SRV-resolved addresses: `least-connections`, `round-robin` or `random`. |
| `srvNameServer` | system resolver | For `chronicle+srv://`, the DNS server to query, as `host` or `host:port`. |
| `authPort` | the first host's port | Port for the `/connect/token` request, when it differs from the gRPC port. |
| `certificatePath` | none | Path to a PKCS#12 (`.p12`/`.pfx`) file or a PEM bundle containing a client certificate and private key. Applied to the gRPC channel and OAuth token request. An empty value is treated as absent. |
| `certificatePassword` | none | Password for a PKCS#12 file or encrypted PEM private key. An empty value without `certificatePath` is ignored; a non-empty value without a path, or with an empty path, is rejected at startup (unlike the .NET client). |

| `caCertificatePath` | none | Path to a PEM file with the certificate authorities the server certificate must chain to, in place of the operating system's trust store. Used only when `skipTlsValidation=false`, for both the gRPC channel and the token request. The file is read whenever the option is set, so a missing or unreadable file, or one without certificates, fails connection startup even while validation is skipped. |
| `skipCompatibilityCheck` | `false` | Skip the server compatibility check. An escape hatch for a known-safe client and kernel skew; it hides every other incompatibility too. |
| `skipKeepAlive` | `false` | Skip the long-lived keep-alive session and its watchdog. Suits short-lived processes such as command line tools and jobs. A client that skips keep-alive cannot host reactors or reducers, because the kernel has no live connection to deliver events on. |
Option names are matched case-insensitively, like the .NET client, and unknown options are kept. An at sign anywhere in the query except in `apiKey`, `certificatePath`, `certificatePassword`, `caCertificatePath`, `loadBalancer` or `srvNameServer` is rejected: it means a separator in the user information was not percent-encoded.
A host without a port uses `35000`. IPv6 addresses use brackets, as in `chronicle://[::1]:35000`.

## TLS

The Chronicle kernel always serves TLS. In development it generates a self-signed certificate on every start, which no client can validate. So by default the Elixir client encrypts the connection but **accepts any server certificate without validating it**. That lets you connect to a development kernel with no setup, but on its own it doesn't protect against a server impersonating your kernel.

:::danger[Turn on certificate validation outside development]
The client logs a warning at startup when a connection to a remote host skips validation.

Give production kernels a certificate your operating system trusts, and add `skipTlsValidation=false` to the connection string:

```text
chronicle://client-id:client-secret@chronicle.example.com:35000?skipTlsValidation=false
```

The Elixir client does not use the configured client certificate to trust the server, unlike the .NET client's fallback. To trust a private certificate authority, or a kernel with a self-signed certificate, while still validating the server, point `caCertificatePath` at a PEM file holding that authority. `skipTlsValidation=true` is for development only.
:::

If your kernel requires mutual TLS, set `certificatePath` to a PKCS#12 (`.p12`/`.pfx`) file or a PEM file containing both the client certificate and private key. Include intermediate certificates in the bundle when the server trusts only the root. Supply `certificatePassword` when the file is password-protected. The client presents the certificate to both the gRPC channel and the OAuth token endpoint; the private key stays in a process-owned signing table rather than the channel credential.

Configure server trust separately from that client identity. A client certificate does not validate the *server*. To trust a private certificate authority, set `caCertificatePath` (with `skipTlsValidation=false`), install it in the operating system's trust store, or supply its certificate in `:cacerts` on a gRPC credential with `verify: :verify_peer`. For example, pass `grpc_options: [cred: GRPC.Credential.new(ssl: [verify: :verify_peer, cacerts: [trusted_der]])]`, where `trusted_der` is the DER-encoded trusted certificate. A gRPC credential controls server trust only for the gRPC channel: the client-credentials token request follows `skipTlsValidation` and `caCertificatePath`, or the system trust store when that is not set. When `certificatePath` is configured, the client certificate is added to the gRPC credential even if you pass your own `:cred`.

With a client certificate, put server-verification options on the `GRPC.Credential` passed as `:cred` through `:grpc_options`, not in `:adapter_opts` `:transport_opts`; adapter-level server-verification options are rejected at startup. Server verification uses Mint/OTP defaults or the caller's credential settings, not the client certificate.

PKCS#12 loading requires the `openssl` executable. If OpenSSL 3 rejects an older PKCS#12 encryption algorithm, the client retries with OpenSSL's legacy provider (`-legacy`), which must be available. The password is passed through standard input, never a command-line argument, and the extracted key stays in memory. An unreadable file, invalid certificate, or wrong password fails connection startup. The certificate is matched to its private key, regardless of bundle order; mismatched bundles fail at startup.

A configured client certificate must use the Mint gRPC adapter, and `disableTls=true` cannot be combined with a client certificate. Conflicting custom TLS identity options and Mint module-level `transport_opts` are rejected at startup because grpc 1.0.5 still merges module options after the credential and would otherwise replace the client identity. The client always sends `enable_push: false` to Mint; application-level `config :grpc, GRPC.Client.Adapters.Mint, client_settings: [...]` must also include `enable_push: false`, or connection startup fails. OTP 28 supports Ed25519 client identities with TLS 1.3 only; for TLS 1.2, use an RSA or ECDSA identity.

The client requires grpc 1.x, Mint 1.11 or later, contracts 19.268.1 or later, and Elixir 1.18 or later. It explicitly selects the Mint adapter; grpc 1.x makes Gun optional and no longer requires you to supervise `GRPC.Client.Supervisor`. If your application calls `GRPC.Stub.connect/2` independently, select `adapter: GRPC.Client.Adapters.Mint` there too (or add Gun as a direct dependency).

## Several hosts and DNS SRV

List several hosts, comma-separated, and the client picks one on every connect and reconnect using the `loadBalancer` strategy:

```text
chronicle://client-id:client-secret@chronicle-1:35000,chronicle-2:35000,chronicle-3:35000
```

`chronicle+srv://` resolves a single name through a DNS SRV lookup of `_chronicle._tcp.<name>` instead. The lookup runs again on every connection attempt, so membership changes are picked up without a restart:

```text
chronicle+srv://chronicle.example.com
```

Client-credential tokens are always requested from the first configured host. Least-connections HTTP probes do not present a client certificate; if your kernel requires mutual TLS on `/connections/count` or `/connections/reserve`, use `loadBalancer=round-robin` or `loadBalancer=random` for multiple hosts.

## Cratis.Chronicle.Client overrides

Some settings can also be passed straight to `Cratis.Chronicle.Client`, where they win over the connection string:

| Client option | Overrides |
|---------------|-----------|
| `:skip_tls_validation` | `skipTlsValidation` |
| `:load_balancer` | `loadBalancer` (`:least_connections`, `:round_robin` or `:random`) |
| `:grpc_options` | Extra options for `GRPC.Stub.connect/2`, such as `:cred` |
| `:reconnect_base_delay`, `:reconnect_max_delay` | The reconnect backoff, in milliseconds. See [Resilience](resilience.md). |

## Examples

Keep the connection string in configuration rather than in code, for example in `config/runtime.exs`:

```elixir
import Config

config :my_app, :chronicle_connection_string, System.fetch_env!("CHRONICLE_CONNECTION_STRING")
```

Then read it when you start the client:

```elixir
{Cratis.Chronicle.Client,
 connection_string: Application.fetch_env!(:my_app, :chronicle_connection_string),
 event_store: "my-app",
 otp_app: :my_app}
```

Typical values:

```text
# Local development kernel
chronicle://chronicle-dev-client:chronicle-dev-secret@localhost:35000

# Production with client credentials and certificate validation
chronicle://my-service:client-secret@chronicle.example.com:35000?skipTlsValidation=false

# Production with an API key and certificate validation
chronicle://chronicle.example.com:35000?apiKey=your-api-key&skipTlsValidation=false
```

`Cratis.Chronicle.Connections.ConnectionString.parse/1` raises `ArgumentError` for a malformed string, so a bad value fails when the client starts rather than on the first call. Don't log a connection string as-is, because it can contain a secret. Crash reports from the gRPC libraries can also print credentials; see [Keep credentials out of crash reports](crash-reports.md).
