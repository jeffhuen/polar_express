# PolarExpress

Comprehensive Elixir SDK for the [Polar API](https://polar.sh/docs/api-reference),
with verified 1:1 feature parity to the official
[TypeScript SDK](https://github.com/polarsource/polar/tree/main/sdk/typescript).

> **Note:** This is an community Elixir SDK for Polar. Polar's official SDKs are
> in TypeScript/JavaScript and Python. This project is generated from the same
> versioned [OpenAPI spec](https://github.com/polarsource/polar/tree/main/docs/openapi)
> that Polar uses to build their official SDKs, follows the same service
> architecture, and is structured to match the official TypeScript SDK.
> The goal is an idiomatic Elixir experience with the same API coverage.

### What's Included

The **SDK layer** provides response structs, typed request params, and
auto-paging pagination — all generated from the spec with full documentation.
The **client layer** handles HTTP execution via Finch with connection pooling,
automatic retries, request encoding, response deserialization, and telemetry.

Together, the complete Polar API surface is covered: 38 service modules,
111 typed params modules, webhook signature verification, and automatic
pagination.

## Installation

### With Igniter (recommended for Phoenix)

> **Beta:** The Igniter installer is new and under active testing.
> [Report issues here.](https://github.com/jeffhuen/polar_express/issues)

If your project uses [Igniter](https://hex.pm/packages/igniter), one command
sets up the webhook plug, controller, route, and setup guidance:

```bash
mix igniter.install polar_express
```

See the [Igniter Installer](guides/igniter-installer.md) guide for a detailed
walkthrough of what the installer does.

### Manual

Add `polar_express` to your dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:polar_express, "~> 0.3.1"}
  ]
end
```

Requires Elixir 1.19+ and OTP 27+.

## Configuration

PolarExpress does not read `config :polar_express`. Read secrets at your
application boundary and pass them explicitly.

Start the default Finch pool in your supervision tree:

```elixir
children = [
  PolarExpress
]
```

Create clients with explicit credentials:

```elixir
client =
  PolarExpress.client(System.fetch_env!("POLAR_ACCESS_TOKEN"),
    server: :sandbox,
    max_retries: 3,
    timeout_ms: 30_000
  )
```

See the [Getting Started](guides/getting-started.md) guide for all config
options.

## Quick Start

```elixir
client = PolarExpress.client(System.fetch_env!("POLAR_ACCESS_TOKEN"))

# Create a customer
{:ok, customer} = PolarExpress.Services.CustomersService.create_customer(client, %{
  email: "jane@example.com"
})

# List products
{:ok, products} = PolarExpress.Services.ProductsService.list_products(client, %{limit: 10})

# Create a checkout
{:ok, checkout} = PolarExpress.Services.CheckoutsService.create_checkout_session(client, %{
  products: ["d8dd2de1-21b7-4a41-8bc3-ce909c0cfe23"],
  success_url: "https://example.com/success"
})
```

Responses are automatically deserialized into typed structs:

```elixir
customer.email      #=> "jane@example.com"
customer.__struct__ #=> PolarExpress.Schemas.CustomerIndividual
```

Pass options per-client for multi-key or multi-server scenarios:

```elixir
client = PolarExpress.client("pk_test_key", server: :sandbox)
client = PolarExpress.client("pk_test_other_key", max_retries: 5)
```

## Features

### SDK

- **Full API coverage** — every endpoint from the Polar OpenAPI spec, with
  dedicated service modules matching the TypeScript SDK layout
- **Response structs** — API responses are deserialized into Elixir structs,
  including nested objects and unions
- **Typed params** — request parameters have dedicated struct modules with
  `@typedoc` annotations sourced from the OpenAPI spec
- **Per-event typed modules** — dedicated modules per webhook event type
  with typed data structs
- **Auto-paging pagination** — lazy `Stream`-based iteration for list endpoints
- **Webhook verification** — Standard Webhooks and Polar's original signing
  scheme, with constant-time comparison and timestamp tolerance
- **OAuth** — `token`, `revoke`, and `introspect` for Polar OAuth flows
- **Documentation** — `@moduledoc`, `@doc`, `@typedoc`, `@spec`, and
  `@deprecated` on all generated modules, sourced from the OpenAPI spec

### Client

- **Finch HTTP client** — modern HTTP/2-capable client with connection pooling
  via NimblePool (replaces legacy Hackney)
- **Automatic retries** — exponential backoff with jitter, for requests that are
  safe to repeat
- **Request encoding** — JSON bodies, form-encoded OAuth token requests, and
  repeated or bracketed query parameters for list and metadata filters
- **Response deserialization** — JSON to structs from each operation's response
  schema
- **Streaming** — chunked response streaming for large payloads and SSE
- **Telemetry** — `:telemetry` events for request lifecycle observability
- **Per-client configuration** — explicit struct with no global app config, safe for
  concurrent use with multiple API keys
- **Test stubs** — process-scoped HTTP stubs via NimbleOwnership for
  `async: true` tests

## Guides

- [Getting Started](guides/getting-started.md) — installation, configuration, first API call, pagination, error handling
- [Igniter Installer](guides/igniter-installer.md) — one-command Phoenix setup (beta)
- [Webhooks](guides/webhooks.md) — signature verification, WebhookPlug setup, typed event modules
- [Testing](guides/testing.md) — process-scoped HTTP stubs with `async: true` support
- [Telemetry](guides/telemetry.md) — request lifecycle events, logging, metrics
- [Upgrade to 0.4](guides/upgrading-to-0.4.md) — the changes to make for Polar API `2027-01`

## Development

```bash
# Sync the OpenAPI spec. The API version is pinned in priv/openapi/API_VERSION;
# pass a version (or `latest` for Polar's in-development Next) to override.
bash scripts/sync_openapi.sh

# Generate the SDK
mix polar_express.generate --clean --stats

# Verify
mix compile --warnings-as-errors
mix test
mix docs --warnings-as-errors
bash scripts/diff_js.sh
```

### Code Generation

The SDK is auto-generated from Polar's versioned
[OpenAPI spec](https://github.com/polarsource/polar/tree/main/docs/openapi)
via `mix polar_express.generate`. The generator produces:

- **40 service modules** matching the TypeScript SDK layout
- **Response schema modules** for structs, enums and unions
- **125 params modules** with `@typedoc` field annotations
- **2 registries** (event types, API version)
- **45 event modules** for typed webhook event handling (44 event types + unknown-event fallback)

A small set of [overrides](lib/polar_express/generator/overrides.ex) handle
cases where the spec's metadata doesn't match the TypeScript SDK's service layout.
Each override is documented with a reason and enforced by tests.

### Parity Testing

TypeScript SDK parity is a hard invariant. The test suite includes parity
assertions comparing the generated endpoint set against both the OpenAPI spec
and the TypeScript SDK fixture tree. `scripts/diff_js.sh` prints a side-by-side
report.

## License

MIT License. See `LICENSE` for details.
