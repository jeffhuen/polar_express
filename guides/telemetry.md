# Telemetry

The library emits [`:telemetry`](https://hexdocs.pm/telemetry) events for every
Polar API request. It does not depend on a logging, metrics or tracing provider:
attach a handler in your application and send the events where you want them.

## Events

Each request made with `PolarExpress.Client.request/4`, `raw_request/4` or
`stream_request/6` (and so each service function) is a
[`:telemetry.span/3`](https://hexdocs.pm/telemetry/telemetry.html#span/3):

| Event | Measurements | Metadata |
|-------|-------------|----------|
| `[:polar_express, :request, :start]` | `system_time`, `monotonic_time` | `method`, `path`, `route`, `server` |
| `[:polar_express, :request, :stop]` | `duration`, `monotonic_time` | `method`, `path`, `route`, `server`, `http_status`, `num_retries`, `request_id`, `error` (on failure) |
| `[:polar_express, :request, :exception]` | `duration`, `monotonic_time` | `method`, `path`, `route`, `server`, `kind`, `reason`, `stacktrace` |

`:exception` is emitted when the request raises, for example from your
`stream_request/6` function.

A streamed non-2xx response is delivered to your function rather than returned
as an error, so its `:stop` event has the `http_status` but no `error`.

### Metadata Fields

| Field | Type | Description |
|-------|------|-------------|
| `method` | `atom` | HTTP method (`:get`, `:post`, etc.) |
| `path` | `String.t()` | Request path with its IDs (e.g. `"/v1/orders/3f2b1c9e"`) |
| `route` | `String.t()` | Path template (e.g. `"/v1/orders/{id}"`) |
| `server` | `atom` | `:production` or `:sandbox` |
| `http_status` | `integer \| nil` | HTTP status code, or `nil` for connection errors |
| `num_retries` | `integer` | Number of retries before the final response (0 = first attempt succeeded) |
| `request_id` | `String.t() \| nil` | ID of the final response, from its `Rndr-Id` header or else `CF-Ray`. Include it when you contact Polar support |
| `error` | `%PolarExpress.Error{} \| nil` | Only present on failure |

Group metrics by `route`, not `path`. Each ID gives a new `path`, and a `path`
can hold personal data, such as an email address you use as an external ID.

Service functions set `route`. If you call `PolarExpress.Client` yourself with an
ID in the path, pass the template; otherwise `route` is the path:

```elixir
PolarExpress.Client.request(client, :get, "/v1/orders/#{id}", route: "/v1/orders/{id}")
```

### Measurements

- `system_time` — `:start` event wall-clock time (from `System.system_time()`)
- `monotonic_time` — monotonic timestamp of the event
- `duration` — elapsed time in native units (use `System.convert_time_unit/3`)

One span covers all attempts, so `duration` includes failed attempts and the
waits between them. It is the time your code waited, not the time Polar took. See
[Single Attempts](#single-attempts) for the latter.

## Logging

Attach a handler to log every PolarExpress request:

```elixir
# lib/my_app/polar_logger.ex
defmodule MyApp.PolarLogger do
  require Logger

  def attach do
    :telemetry.attach(
      "polar-logger",
      [:polar_express, :request, :stop],
      &__MODULE__.handle_event/4,
      nil
    )
  end

  def handle_event(_event, %{duration: duration}, meta, _config) do
    ms = System.convert_time_unit(duration, :native, :millisecond)

    summary =
      "Polar #{meta.method} #{meta.route} #{meta.http_status} in #{ms}ms " <>
        "retries=#{meta.num_retries} request_id=#{meta.request_id}"

    case meta do
      %{error: error} -> Logger.warning("#{summary}: #{error.message}")
      _ -> Logger.info(summary)
    end
  end
end
```

Call `MyApp.PolarLogger.attach()` in your application's `start/2`. Handlers run in
the process that makes the request, so keep them fast.

## Metrics

Define metrics with
[`telemetry_metrics`](https://hexdocs.pm/telemetry_metrics), which new Phoenix
applications include, and report them with the reporter for your provider:

```elixir
import Telemetry.Metrics

[
  # Latency and number of requests by endpoint and status, which is nil for
  # connection errors
  distribution("polar_express.request.stop.duration",
    unit: {:native, :millisecond},
    tags: [:method, :route, :http_status],
    reporter_options: [buckets: [50, 100, 250, 500, 1_000, 5_000]]
  ),
  # Retries
  sum("polar_express.request.stop.num_retries",
    measurement: fn _measurements, metadata -> metadata.num_retries end,
    tags: [:method, :route]
  )
]
```

## Single Attempts

Finch emits its own events for each HTTP attempt, for waits on its connection
pool, and for new connections. Use them to measure Polar's latency without
retries. For example, `[:finch, :request, :stop]` has the `duration` of one
attempt. See
[`Finch.Telemetry`](https://hexdocs.pm/finch/Finch.Telemetry.html) for the list.

These events cover every request in your application that uses Finch. Match on the
`:name` in their metadata, which is `PolarExpress.Finch` unless you set `:finch`.

> #### Finch events contain your API key {: .warning}
>
> The `:request` in their metadata includes the `Authorization` header. Do not log
> that metadata as a whole.
