defmodule PolarExpress.Error do
  @moduledoc """
  Polar API error.

  All API errors are returned as `{:error, %PolarExpress.Error{}}` tuples. The
  struct is also an exception, raised where there is no tuple to return (for
  example when `PolarExpress.ListObject.auto_paging_stream/4` fails to fetch a
  page).

  Errors built by the SDK have a readable string `message`. For validation
  errors, `detail` keeps the structured list returned by the API:

      %PolarExpress.Error{
        message: "body.email: value is not a valid email address",
        detail: [%{"loc" => ["body", "email"], "msg" => "...", "type" => "..."}]
      }

  ## Error Types

    * `:api_error` - Generic API error
    * `:authentication_error` - Invalid API key (401)
    * `:forbidden_error` - Insufficient permissions (403)
    * `:validation_error` - Invalid parameters (400, 422)
    * `:not_found_error` - Resource not found (404)
    * `:rate_limit_error` - Too many requests (429)
    * `:api_connection_error` - Network/connection failure
    * `:invalid_response_error` - Successful response body could not be decoded
    * `:signature_verification_error` - Webhook signature mismatch

  Polar's own error name, such as `"ResourceNotFound"` or
  `"AlreadyCanceledSubscription"`, is in `error_code`.

  `request_id` identifies the request in the logs of Polar's hosting provider. It
  is the `Rndr-Id` response header, or `CF-Ray` when Cloudflare answered before
  the request reached Polar.
  """

  @type error_type ::
          :api_error
          | :authentication_error
          | :forbidden_error
          | :validation_error
          | :not_found_error
          | :rate_limit_error
          | :api_connection_error
          | :invalid_response_error
          | :signature_verification_error

  @type t :: %__MODULE__{
          type: error_type(),
          message: String.t() | nil,
          detail: String.t() | [map()] | nil,
          error_code: String.t() | nil,
          http_status: integer() | nil,
          http_body: String.t() | nil,
          http_headers: [{String.t(), String.t()}] | nil,
          request_id: String.t() | nil,
          retry_after: number() | nil
        }

  defexception [
    :type,
    :message,
    :detail,
    :error_code,
    :http_status,
    :http_body,
    :http_headers,
    :request_id,
    :retry_after
  ]

  @impl true
  def message(%__MODULE__{message: message}), do: message || "Polar API error"

  @doc "Build an error from an HTTP response."
  @spec from_response(integer(), String.t(), [{String.t(), String.t()}]) :: t()
  def from_response(status, body, headers) do
    retry_after = get_header(headers, "retry-after")

    # Polar returns error objects shaped like
    # {"error": "ResourceNotFound", "detail": "message"} and, for validation
    # errors, {"detail": [%{"loc" => [...], "msg" => "...", "type" => "..."}]}.
    error_data =
      case JSON.decode(body) do
        {:ok, %{} = data} -> data
        _ -> %{}
      end

    error_code = binary_value(error_data["type"]) || binary_value(error_data["error"])

    %__MODULE__{
      type: status_to_error_type(status),
      message: error_message(status, error_data, error_code),
      detail: error_data["detail"],
      error_code: error_code,
      http_status: status,
      http_body: body,
      http_headers: headers,
      request_id: request_id(headers),
      retry_after: parse_retry_after(retry_after)
    }
  end

  @doc "Build a network/connection error."
  @spec connection_error(String.t()) :: t()
  def connection_error(message) do
    %__MODULE__{type: :api_connection_error, message: message}
  end

  @doc "Build an error for a successful HTTP response with an invalid JSON body."
  @spec invalid_response_error(String.t(), integer(), String.t(), [{String.t(), String.t()}]) ::
          t()
  def invalid_response_error(message, status, body, headers) do
    %__MODULE__{
      type: :invalid_response_error,
      message: message,
      http_status: status,
      http_body: body,
      http_headers: headers,
      request_id: request_id(headers)
    }
  end

  @doc false
  # Polar sends no request ID of its own. Its host (Render) and its CDN
  # (Cloudflare) each add one; the CDN's is all there is on its own errors.
  @spec request_id([{String.t(), String.t()}]) :: String.t() | nil
  def request_id(headers), do: get_header(headers, "rndr-id") || get_header(headers, "cf-ray")

  @doc "Build a webhook signature verification error."
  @spec signature_verification_error(String.t()) :: t()
  def signature_verification_error(message) do
    %__MODULE__{type: :signature_verification_error, message: message}
  end

  @replayable_statuses [408, 429, 500, 502, 503, 504]
  @idempotent_methods [:get, :head, :put, :delete]

  @doc """
  Returns true if the failure may be temporary: a connection error, 408, 429 or
  any 5xx.

  It does not say that repeating the request is safe. After a connection error,
  a 408 or a 5xx, Polar may already have applied a `POST` or `PATCH`, and sending
  it again can, for example, create a second refund. Use `retryable?/2` to decide
  whether to repeat a request.
  """
  @spec retryable?(t()) :: boolean()
  def retryable?(%__MODULE__{type: :api_connection_error}), do: true

  def retryable?(%__MODULE__{http_status: status}) when is_integer(status),
    do: status in [408, 429] or status >= 500

  def retryable?(_), do: false

  @doc """
  Returns true if a request with this HTTP `method` is safe to repeat after the
  error. `PolarExpress.Client.request/4` retries by the same rule:

    * `:get`, `:head`, `:put` and `:delete` are idempotent. Repeat them after a
      connection error or a 408, 429, 500, 502, 503 or 504.
    * Repeat `:post` and `:patch` only after a 429 that carries `Retry-After`,
      because Polar may already have applied them after any other failure.

  Wait for `:retry_after` seconds first when it is set.
  """
  @spec retryable?(t(), atom()) :: boolean()
  def retryable?(%__MODULE__{} = error, method) when method in @idempotent_methods,
    do: error.type == :api_connection_error or error.http_status in @replayable_statuses

  def retryable?(%__MODULE__{http_status: 429, retry_after: retry_after}, _method),
    do: retry_after != nil

  def retryable?(%__MODULE__{}, _method), do: false

  defp error_message(status, data, error_code) do
    binary_value(data["message"]) ||
      detail_message(data["detail"]) ||
      binary_value(data["error_description"]) ||
      error_code ||
      "Polar API request failed with HTTP status #{status}"
  end

  defp detail_message([_ | _] = errors), do: Enum.map_join(errors, "; ", &format_detail/1)
  defp detail_message(%{} = detail), do: JSON.encode!(detail)
  defp detail_message(detail), do: binary_value(detail)

  # FastAPI validation error: {"loc": ["body", "email"], "msg": "...", "type": "..."}
  defp format_detail(%{"loc" => [_ | _] = loc, "msg" => msg}) when is_binary(msg),
    do: "#{Enum.join(loc, ".")}: #{msg}"

  defp format_detail(%{"msg" => msg}) when is_binary(msg), do: msg
  defp format_detail(other), do: JSON.encode!(other)

  defp binary_value(value) when is_binary(value) and value != "", do: value
  defp binary_value(_), do: nil

  defp status_to_error_type(401), do: :authentication_error
  defp status_to_error_type(403), do: :forbidden_error
  defp status_to_error_type(404), do: :not_found_error
  defp status_to_error_type(400), do: :validation_error
  defp status_to_error_type(422), do: :validation_error
  defp status_to_error_type(429), do: :rate_limit_error
  defp status_to_error_type(_status), do: :api_error

  defp get_header(headers, name) do
    case List.keyfind(headers, name, 0) do
      {_, value} -> value
      nil -> nil
    end
  end

  defp parse_retry_after(nil), do: nil

  defp parse_retry_after(value) do
    case Float.parse(value) do
      {seconds, _} -> seconds
      :error -> nil
    end
  end
end
