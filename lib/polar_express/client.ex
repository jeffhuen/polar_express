defmodule PolarExpress.Client do
  @moduledoc """
  Polar API client. Holds configuration and executes HTTP requests.

  Create a client via `PolarExpress.client/1` or `PolarExpress.client/2`:

      client = PolarExpress.client("pk_test_...", server: :sandbox)

      # Execute a request
      {:ok, org} = PolarExpress.Client.request(client, :get, "/v1/organizations/")
  """

  alias PolarExpress.{Deserializer, Error}

  @type server :: :production | :sandbox
  @type scalar :: String.t() | number() | boolean() | atom() | nil
  @type json_value :: scalar() | [json_value()] | %{optional(String.t()) => json_value()}
  @type response_data :: struct() | PolarExpress.ListObject.t() | json_value()
  @type raw_response :: %{status: integer(), headers: list(), body: binary()}

  @type t :: %__MODULE__{
          api_key: String.t(),
          server: server(),
          base_url: String.t(),
          api_version: String.t(),
          max_retries: non_neg_integer(),
          timeout_ms: pos_integer(),
          finch: atom()
        }

  # Delays above this are not waited out; see `status_retry_delay/4`.
  @max_backoff_ms 60_000
  @retryable_statuses [408, 429, 500, 502, 503, 504]
  @idempotent_methods [:get, :head, :put, :delete]

  @derive {Inspect, except: [:api_key]}
  defstruct [
    :api_key,
    server: :production,
    base_url: "https://api.polar.sh",
    api_version: PolarExpress.APIVersion.version(),
    max_retries: 2,
    timeout_ms: 30_000,
    finch: PolarExpress.Finch
  ]

  @doc """
  Execute an API request.

  ## Options

    * `:params` - Request parameters (map or generated `PolarExpress.Params.*`
      struct). GET, HEAD and DELETE send them in the query string, other methods
      in the body. Unset (`nil`) fields of a `Params` struct are not sent. A
      `nil` in a plain map is sent: as JSON `null` in a body (which clears a
      field) and as an empty value in a query string, so that a filter built
      from a missing value is never silently dropped. Form bodies omit it.
    * `:resource` - Schema module,
      `{:union, :discriminated, property, %{value => module}}` or
      `{:union, :variants, [module]}`, used to cast the response
    * `:encoding` - `:json` (default) or `:form` for an
      `application/x-www-form-urlencoded` body
    * `:auth` - `false` sends no `Authorization` header (default: `true`)
    * `:api_key` - Overrides the client's API key for this request
    * `:api_version` - Overrides the client's Polar API version for this request,
      sent as the `Polar-Version` header
    * `:route` - Path template for telemetry, such as `"/v1/orders/{id}"`
      (default: the path). The generated services set it; pass it when you call
      this function with an ID in the path

  ## Retries

  Up to `client.max_retries` retries, with exponential backoff or the server's
  `Retry-After` delay:

    * GET, HEAD, PUT and DELETE, which are idempotent, retry connection errors
      and 408, 429, 500, 502, 503 and 504.
    * POST and PATCH retry only a 429 that carries `Retry-After`, so they are
      never replayed after an ambiguous failure.

  A `Retry-After` longer than 60 seconds returns the error immediately; see
  `PolarExpress.Error` `:retry_after`.
  """
  @spec request(t(), atom(), String.t(), keyword()) ::
          {:ok, response_data()} | {:error, Error.t()}
  def request(%__MODULE__{} = client, method, path, opts \\ []) do
    span(client, method, path, opts, fn ->
      opts = normalize_opts(opts)
      request = build_request(client, method, path, opts)
      cast_opts = Keyword.take(opts, [:resource])

      {result, response_meta} = execute_with_retries(client, request, 0, cast_opts)
      {remember_request(result, method, path, opts), response_meta}
    end)
  end

  @doc """
  Execute an API request and return the raw successful response without
  deserialization.

  Returns `{:ok, %{status: integer, headers: list, body: binary}}` for `2xx`
  responses, or `{:error, Error.t()}` on API or connection failures.

  Takes the same options as `request/4`, except `:resource`. It does not retry.
  """
  @spec raw_request(t(), atom(), String.t(), keyword()) ::
          {:ok, raw_response()} | {:error, Error.t()}
  def raw_request(%__MODULE__{} = client, method, path, opts \\ []) do
    span(client, method, path, opts, fn ->
      request = build_request(client, method, path, normalize_opts(opts))

      case do_request(client, request) do
        {:ok, status, resp_headers, resp_body} when status in 200..299 ->
          result = {:ok, %{status: status, headers: resp_headers, body: resp_body}}
          {result, response_meta(status, resp_headers, 0)}

        {:ok, status, resp_headers, resp_body} ->
          result = {:error, Error.from_response(status, resp_body, resp_headers)}
          {result, response_meta(status, resp_headers, 0)}

        {:error, reason} ->
          result = {:error, Error.connection_error("Request failed: #{inspect(reason)}")}
          {result, response_meta(nil, [], 0)}
      end
    end)
  end

  @doc """
  Execute a streaming API request.

  Streams the response body through `fun`, which receives chunks as they arrive.
  The function signature is `(chunk, acc -> acc)` where chunk is one of:

    * `{:status, integer()}` — HTTP status code
    * `{:headers, [{String.t(), String.t()}]}` — response headers
    * `{:data, binary()}` — body chunk
    * `{:trailers, [{String.t(), String.t()}]}` — response trailers, if any

  Returns `{:ok, acc}` with the final accumulator, or `{:error, Error.t()}` on
  connection failures. A non-2xx response is not an error here: check the
  `:status` chunk.

  Takes the same options as `request/4`, except `:resource`. It does not retry.

  ## Example

      PolarExpress.Client.stream_request(
        client,
        :get,
        "/v1/orders/export",
        fn
          {:data, data}, acc -> [acc, data]
          _other, acc -> acc
        end,
        []
      )
  """
  @spec stream_request(t(), atom(), String.t(), (term(), acc -> acc), acc, keyword()) ::
          {:ok, acc} | {:error, Error.t()}
        when acc: term()
  def stream_request(%__MODULE__{} = client, method, path, fun, acc, opts \\ []) do
    # Carry the status and headers next to the caller's accumulator for telemetry.
    tracking_fun = fn
      {:status, status} = chunk, {_, headers, acc} -> {status, headers, fun.(chunk, acc)}
      {:headers, headers} = chunk, {status, _, acc} -> {status, headers, fun.(chunk, acc)}
      chunk, {status, headers, acc} -> {status, headers, fun.(chunk, acc)}
    end

    span(client, method, path, opts, fn ->
      request = build_request(client, method, path, normalize_opts(opts))

      case do_stream(client, request, tracking_fun, {nil, [], acc}) do
        {:ok, {status, headers, acc}} ->
          {{:ok, acc}, response_meta(status, headers, 0)}

        {:error, reason, {status, headers, _acc}} ->
          result = {:error, Error.connection_error("Stream failed: #{inspect(reason)}")}
          {result, response_meta(status, headers, 0)}
      end
    end)
  end

  @doc false
  # Percent-encodes one path segment for the generated services.
  @spec encode_path_param(String.Chars.t()) :: String.t()
  def encode_path_param(value) do
    case to_string(value) do
      segment when segment in ["", ".", ".."] ->
        raise ArgumentError, "invalid path parameter: #{inspect(segment)}"

      segment ->
        URI.encode(segment, &URI.char_unreserved?/1)
    end
  end

  @doc false
  # The plain map of `:params` as they are sent; also used to merge params when
  # paginating.
  @spec normalize_params(map() | struct() | keyword() | nil) :: map()
  def normalize_params(nil), do: %{}

  # A keyword list may repeat a key, which means several values for it.
  def normalize_params(params) when is_list(params) do
    Enum.reduce(params, %{}, fn {key, value}, acc ->
      Map.update(acc, key, value, &(List.wrap(&1) ++ List.wrap(value)))
    end)
  end

  # Generated `Params` structs are sent without their unset (`nil`) fields.
  # Anything else is sent as given.
  def normalize_params(%module{} = params) do
    case Atom.to_string(module) do
      "Elixir.PolarExpress.Params." <> _ ->
        params |> Map.from_struct() |> Map.reject(fn {_key, value} -> is_nil(value) end)

      _ ->
        params
    end
  end

  def normalize_params(params), do: params

  # -- Request Encoding -------------------------------------------------------

  defp normalize_opts(opts) do
    case Keyword.fetch(opts, :params) do
      {:ok, params} -> Keyword.put(opts, :params, normalize_params(params))
      :error -> opts
    end
  end

  defp build_request(client, method, path, opts) do
    params = Keyword.get(opts, :params, %{})
    encoding = Keyword.get(opts, :encoding, :json)
    headers = build_headers(client, opts)

    {url, headers, body} =
      encode_request(method, client.base_url <> path, headers, params, encoding)

    %{method: method, url: url, headers: headers, body: body}
  end

  defp encode_request(method, url, headers, params, _encoding)
       when method in [:get, :head, :delete] do
    case encode_query(params) do
      "" -> {url, headers, nil}
      query -> {url <> "?" <> query, headers, nil}
    end
  end

  defp encode_request(_method, url, headers, params, _encoding) when params == %{} do
    {url, headers, nil}
  end

  defp encode_request(_method, url, headers, params, :json) do
    {url, [{"content-type", "application/json"} | headers], JSON.encode!(params)}
  end

  defp encode_request(_method, url, headers, params, :form) do
    headers = [{"content-type", "application/x-www-form-urlencoded"} | headers]
    # A form has no `null`; an empty value would mean an empty string.
    {url, headers, params |> Enum.reject(fn {_key, value} -> is_nil(value) end) |> encode_query()}
  end

  # OpenAPI `form`/`explode` for lists and `deepObject` for maps.
  defp encode_query(params) do
    params
    |> Enum.flat_map(fn {key, value} -> query_pairs(to_string(key), value) end)
    |> URI.encode_query()
  end

  defp query_pairs(name, values) when is_list(values) do
    Enum.flat_map(values, &query_pairs(name, &1))
  end

  defp query_pairs(name, %DateTime{} = value), do: [{name, DateTime.to_iso8601(value)}]

  defp query_pairs(name, %{} = map) when not is_struct(map) do
    Enum.flat_map(map, fn {key, value} -> query_pairs("#{name}[#{key}]", value) end)
  end

  defp query_pairs(name, value), do: [{name, to_string(value)}]

  # -- HTTP Execution ---------------------------------------------------------

  defp span(client, method, path, opts, fun) do
    route = Keyword.get(opts, :route, path)
    metadata = %{method: method, path: path, route: route, server: client.server}

    :telemetry.span([:polar_express, :request], metadata, fn ->
      {result, response_meta} = fun.()
      stop_metadata = Map.merge(metadata, response_meta)

      case result do
        {:ok, _} -> {result, stop_metadata}
        {:error, error} -> {result, Map.put(stop_metadata, :error, error)}
      end
    end)
  end

  # Lets `PolarExpress.ListObject` fetch the following pages of a GET list.
  defp remember_request({:ok, %PolarExpress.ListObject{} = list}, :get, path, opts) do
    {:ok, %{list | request: %{path: path, opts: opts}}}
  end

  defp remember_request(result, _method, _path, _opts), do: result

  defp execute_with_retries(client, request, attempt, cast_opts) do
    case do_request(client, request) do
      # No content: 204, and the bodiless 202 "still generating" receipts.
      {:ok, status, resp_headers, body} when status == 204 or (status == 202 and body == "") ->
        {{:ok, nil}, response_meta(status, resp_headers, attempt)}

      {:ok, status, resp_headers, resp_body} when status in 200..299 ->
        result = decode_success(status, resp_headers, resp_body, cast_opts)
        {result, response_meta(status, resp_headers, attempt)}

      {:ok, status, resp_headers, resp_body} ->
        error = Error.from_response(status, resp_body, resp_headers)
        delay = status_retry_delay(request.method, status, error.retry_after, attempt)
        meta = response_meta(status, resp_headers, attempt)
        retry_or_fail(client, request, attempt, cast_opts, delay, {{:error, error}, meta})

      {:error, reason} ->
        delay = if request.method in @idempotent_methods, do: backoff_ms(attempt)
        error = Error.connection_error("Request failed: #{inspect(reason)}")
        meta = response_meta(nil, [], attempt)
        retry_or_fail(client, request, attempt, cast_opts, delay, {{:error, error}, meta})
    end
  end

  # A `nil` delay means the failure must not be retried.
  defp retry_or_fail(client, request, attempt, cast_opts, delay, failure) do
    if delay && attempt < client.max_retries do
      Process.sleep(delay)
      execute_with_retries(client, request, attempt + 1, cast_opts)
    else
      failure
    end
  end

  defp response_meta(http_status, resp_headers, num_retries) do
    %{
      http_status: http_status,
      num_retries: num_retries,
      request_id: Error.request_id(resp_headers)
    }
  end

  defp decode_success(status, resp_headers, resp_body, cast_opts) do
    case JSON.decode(resp_body) do
      {:ok, data} -> {:ok, Deserializer.cast(data, cast_opts)}
      {:error, _} -> {:error, invalid_json_response(status, resp_headers, resp_body)}
    end
  end

  defp invalid_json_response(status, resp_headers, resp_body) do
    Error.invalid_response_error(
      "Expected a JSON response body. Use raw_request/4 for non-JSON responses.",
      status,
      resp_body,
      resp_headers
    )
  end

  # Check for a test stub first; fall through to Finch if none registered.
  defp do_request(client, %{method: method, url: url, headers: headers, body: body} = request) do
    case PolarExpress.Test.fetch_stub() do
      {:ok, stub_fn} ->
        {status, resp_headers, resp_body} = stub_fn.(request)
        {:ok, status, resp_headers, resp_body}

      :error ->
        req = Finch.build(method, url, headers, body)

        case Finch.request(req, client.finch, receive_timeout: client.timeout_ms) do
          {:ok, %Finch.Response{status: status, body: resp_body, headers: resp_headers}} ->
            {:ok, status, resp_headers, resp_body}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  defp do_stream(
         client,
         %{method: method, url: url, headers: headers, body: body} = request,
         fun,
         acc
       ) do
    case PolarExpress.Test.fetch_stub() do
      {:ok, stub_fn} ->
        {status, resp_headers, resp_body} = stub_fn.(request)
        chunks = [status: status, headers: resp_headers, data: resp_body]
        {:ok, Enum.reduce(chunks, acc, fun)}

      :error ->
        req = Finch.build(method, url, headers, body)
        Finch.stream(req, client.finch, acc, fun, receive_timeout: client.timeout_ms)
    end
  end

  defp status_retry_delay(method, status, retry_after, attempt) do
    cond do
      not retryable_status?(method, status, retry_after) -> nil
      is_nil(retry_after) -> backoff_ms(attempt)
      retry_after * 1000 > @max_backoff_ms -> nil
      true -> max(ceil(retry_after * 1000), 0)
    end
  end

  defp retryable_status?(method, status, _retry_after) when method in @idempotent_methods do
    status in @retryable_statuses
  end

  defp retryable_status?(_method, status, retry_after) do
    status == 429 and retry_after != nil
  end

  # 500ms * 2^attempt, capped at 60s, plus up to 50% jitter.
  defp backoff_ms(attempt) do
    base = min(500 * Integer.pow(2, attempt), @max_backoff_ms)
    base + trunc(base * 0.5 * :rand.uniform())
  end

  # -- Headers ----------------------------------------------------------------

  defp build_headers(client, opts) do
    headers = [
      {"user-agent", user_agent()},
      {"accept", "application/json"},
      {"polar-version", Keyword.get(opts, :api_version, client.api_version)}
    ]

    if Keyword.get(opts, :auth, true) do
      api_key = Keyword.get(opts, :api_key, client.api_key)
      [{"authorization", "Bearer #{api_key}"} | headers]
    else
      headers
    end
  end

  # -- User-Agent -------------------------------------------------------------

  defp user_agent do
    "polar-express/elixir #{PolarExpress.version()}"
  end
end
