# polar_express

Elixir SDK for the Polar API, generated from Polar's versioned OpenAPI spec.

## Client

Every API call takes a client as its first argument. There is no application
config and no zero-arity client: read the token yourself and pass it in.

```elixir
client = PolarExpress.client(System.fetch_env!("POLAR_ACCESS_TOKEN"), server: :sandbox)
```

Options: `:server` (`:production` default, or `:sandbox`), `:base_url`,
`:max_retries`, `:timeout_ms`, `:finch`. Any other `:server` value raises.

Start the default Finch pool by adding `PolarExpress` to your supervision tree.

## Modules

- `PolarExpress.Services.*Service` — one module per API resource
- `PolarExpress.Schemas.*` — response structs
- `PolarExpress.Params.*Params` — request parameter types
- `PolarExpress.Events.*` — per-event webhook modules

## Calls

```elixir
alias PolarExpress.Services.CustomersService

case CustomersService.create_customer(client, %{email: "jane@example.com"}) do
  {:ok, customer} -> customer
  {:error, %PolarExpress.Error{type: :validation_error, message: message}} -> message
end
```

Signatures are `function(client, params \\ %{}, opts \\ [])`, or
`function(client, id, params \\ %{}, opts \\ [])` for one resource. Pass path IDs
raw: the SDK URL-encodes them.

Params are maps with atom or string keys. List values filter by any of the
values; a `metadata` map filters by metadata. In a plain map, `nil` is sent (as
an empty query value, or JSON `null` in a body), so leave a key out to not filter
on it. Unset fields of a `Params` struct are not sent.

## Retries

The client retries requests that are safe to repeat; `PolarExpress.Client.request/4`
documents the rules. `POST` and `PATCH` are not replayed after a network error or
a 5xx. Before repeating a failed request yourself, call
`PolarExpress.Error.retryable?(error, method)`; `retryable?/1` does not say that
repeating is safe. Polar has no general idempotency key, so when it returns
false, check the resource first.
For event ingestion, set `external_id` on each event to deduplicate.

## Pagination

```elixir
{:ok, page} = CustomersService.list_customers(client, %{limit: 100})

page
|> PolarExpress.ListObject.auto_paging_stream(client)
|> Enum.take(250)
```

The stream reuses the filters of the first request. It raises
`PolarExpress.Error` if a later page fails.

## Webhooks

Put `PolarExpress.WebhookPlug` before `Plug.Parsers`, which consumes the body:

```elixir
plug PolarExpress.WebhookPlug,
  secret: {System, :fetch_env!, ["POLAR_WEBHOOK_SECRET"]},
  path: "/webhook/polar"

plug Plug.Parsers, ...
```

The verified event is in `conn.assigns.polar_express_event`. To verify without
the plug:

```elixir
{:ok, event} = PolarExpress.Webhook.construct_event(raw_body, headers, secret)
```

`headers` is a map with the `"webhook-id"`, `"webhook-timestamp"` and
`"webhook-signature"` keys.

## File uploads

There is no multipart request. `FilesService.create_file/3` returns presigned
URLs in `upload.parts`; upload the bytes to those URLs, then call
`FilesService.complete_file_upload/4`.

## OAuth

`PolarExpress.OAuth.token/3`, `revoke/3` and `introspect/3` send form-encoded
requests that authenticate with the `client_id` and `client_secret` params, not
with the client's access token.

## Testing

```elixir
# test/test_helper.exs
PolarExpress.Test.start()

# in a test
PolarExpress.Test.stub(fn %{method: :get} ->
  {200, [], ~s({"items": [], "pagination": {"total_count": 0, "max_page": 0}})}
end)
```

The stub receives `%{method, url, headers, body}`, returns
`{status, headers, body}`, and is scoped to the test process.
