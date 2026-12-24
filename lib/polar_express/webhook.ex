defmodule PolarExpress.Webhook do
  @moduledoc """
  Webhook signature verification and event construction.

  Polar uses the [Standard Webhooks](https://github.com/standard-webhooks/standard-webhooks)
  specification. Each webhook request includes three headers:

    * `webhook-id` — unique message identifier
    * `webhook-timestamp` — Unix epoch seconds
    * `webhook-signature` — `v1,<base64>` HMAC-SHA256 signature

  ## Signing secrets

  Polar secrets generated on or after 2026-09-08 sign with the Standard Webhooks
  scheme: the HMAC key is the Base64-decoded part after the `whsec_` prefix.
  Older secrets use the whole secret string, prefix included, as the key.
  A signature made with either key is accepted, so pass the secret exactly as
  Polar shows it.

  ## Usage

      headers = %{
        "webhook-id" => msg_id,
        "webhook-timestamp" => timestamp,
        "webhook-signature" => signature
      }

      case PolarExpress.Webhook.construct_event(payload, headers, secret) do
        {:ok, event} -> handle_event(event)
        {:error, error} -> send_resp(conn, 400, error.message)
      end

  Most users should use `PolarExpress.WebhookPlug` instead, which handles all
  of this automatically.
  """

  alias PolarExpress.{Deserializer, Error, EventTypes, Resources}

  @typedoc """
  Standard Webhooks headers sent by Polar with every webhook request.

    * `"webhook-id"` — unique message identifier (used in signature and for deduplication)
    * `"webhook-timestamp"` — Unix epoch seconds as a string
    * `"webhook-signature"` — one or more `v1,<base64>` HMAC-SHA256 signatures (space-separated)
  """
  @type headers :: %{
          required(String.t()) => String.t()
        }

  @typedoc "Options for webhook verification."
  @type verify_opts :: [tolerance: pos_integer()]

  @default_tolerance 300

  @doc """
  Verify a webhook signature and construct a typed event struct.

  Parses the JSON payload, verifies the HMAC-SHA256 signature against the
  Standard Webhooks headers, and deserializes the event data into the
  appropriate schema struct (e.g. `PolarExpress.Schemas.Order` for `"order.paid"`).
  Unknown event types are returned with raw map data.

  ## Parameters

    * `payload` - Raw request body (binary string, NOT parsed JSON)
    * `headers` - Standard Webhooks headers (see `t:headers/0`)
    * `secret` - Webhook endpoint signing secret (`whsec_...`), as shown by Polar
    * `opts` - See `t:verify_opts/0`

  ## Examples

      headers = %{
        "webhook-id" => "msg_2Lml0nCjGr...",
        "webhook-timestamp" => "1714000000",
        "webhook-signature" => "v1,K7rRz..."
      }

      case PolarExpress.Webhook.construct_event(raw_body, headers, secret) do
        {:ok, %PolarExpress.Resources.Event{type: "order.paid", data: order}} ->
          fulfill_order(order)

        {:error, %PolarExpress.Error{message: msg}} ->
          Logger.warning("Webhook rejected: \#{msg}")
      end
  """
  @spec construct_event(binary(), headers(), String.t(), verify_opts()) ::
          {:ok, Resources.Event.t()} | {:error, Error.t()}
  def construct_event(payload, headers, secret, opts \\ []) do
    with :ok <- verify_headers(payload, headers, secret, opts),
         {:ok, data} <- decode_payload(payload) do
      event_type = data["type"]
      schema_mod = Map.get(EventTypes.event_type_to_schema(), event_type)

      typed_data =
        if schema_mod do
          Deserializer.cast(data["data"], resource: schema_mod)
        else
          data["data"]
        end

      {:ok,
       %PolarExpress.Resources.Event{
         type: event_type,
         timestamp: data["timestamp"],
         data: typed_data
       }}
    end
  end

  defp decode_payload(payload) do
    case JSON.decode(payload) do
      {:ok, data} -> {:ok, data}
      {:error, _} -> {:error, Error.signature_verification_error("Invalid JSON payload")}
    end
  end

  @doc """
  Verify Standard Webhooks headers without constructing the event.

  Checks the secret is not empty, the required headers are present, the
  timestamp is within the tolerance window (bidirectional — rejects both stale
  and future-dated events), and at least one `v1` signature matches an expected
  HMAC-SHA256 (see "Signing secrets" above) using constant-time comparison.

  ## Parameters

    * `payload` - Raw request body (binary string)
    * `headers` - Standard Webhooks headers (see `t:headers/0`)
    * `secret` - Webhook endpoint signing secret (`whsec_...`)
    * `opts` - See `t:verify_opts/0`
  """
  @spec verify_headers(binary(), headers(), String.t(), verify_opts()) ::
          :ok | {:error, Error.t()}
  def verify_headers(payload, headers, secret, opts \\ []) do
    tolerance = Keyword.get(opts, :tolerance, @default_tolerance)

    msg_id = headers["webhook-id"]
    timestamp_str = headers["webhook-timestamp"]
    sig_header = headers["webhook-signature"]

    with :ok <- validate_secret(secret),
         :ok <- validate_required_headers(msg_id, timestamp_str, sig_header),
         {:ok, timestamp} <- parse_timestamp(timestamp_str),
         {:ok, signatures} <- parse_signatures(sig_header),
         :ok <- verify_timestamp(timestamp, tolerance) do
      verify_signature(msg_id, timestamp, payload, secret, signatures)
    end
  end

  @doc """
  Compute a Base64-encoded HMAC-SHA256 signature for a payload.

  The signed content follows the Standard Webhooks format:

      "{msg_id}.{timestamp}.{payload}"

  `key` is used as the raw HMAC key. Passing the full secret string produces
  the signature of Polar's original scheme, which verification accepts for any
  secret, so this is convenient for signing test requests.
  """
  @spec compute_signature(String.t(), integer(), binary(), binary()) :: String.t()
  def compute_signature(msg_id, timestamp, payload, key) do
    signed_content = "#{msg_id}.#{timestamp}.#{payload}"

    :crypto.mac(:hmac, :sha256, key, signed_content)
    |> Base.encode64()
  end

  # -- Private ----------------------------------------------------------------

  defp validate_secret(""),
    do: {:error, Error.signature_verification_error("Secret can't be empty")}

  defp validate_secret(_), do: :ok

  defp validate_required_headers(nil, _, _),
    do: {:error, Error.signature_verification_error("Missing webhook-id header")}

  defp validate_required_headers(_, nil, _),
    do: {:error, Error.signature_verification_error("Missing webhook-timestamp header")}

  defp validate_required_headers(_, _, nil),
    do: {:error, Error.signature_verification_error("Missing webhook-signature header")}

  defp validate_required_headers(_, _, _), do: :ok

  defp parse_timestamp(timestamp_str) do
    case Integer.parse(timestamp_str) do
      {ts, ""} ->
        {:ok, ts}

      _ ->
        {:error,
         Error.signature_verification_error("Invalid webhook-timestamp: #{timestamp_str}")}
    end
  end

  # Standard Webhooks signature header format:
  # "v1,<base64sig>" or "v1,<sig1> v1,<sig2>" (space-separated, multiple sigs)
  defp parse_signatures(sig_header) do
    signatures =
      sig_header
      |> String.split(" ", trim: true)
      |> Enum.flat_map(fn entry ->
        case String.split(entry, ",", parts: 2) do
          ["v1", sig] -> [sig]
          _ -> []
        end
      end)

    if signatures == [] do
      {:error,
       Error.signature_verification_error("No v1 signatures found in webhook-signature header")}
    else
      {:ok, signatures}
    end
  end

  defp verify_timestamp(timestamp, tolerance) do
    now = System.system_time(:second)
    age = abs(now - timestamp)

    if age > tolerance do
      {:error,
       Error.signature_verification_error(
         "Timestamp outside the tolerance zone (#{age}s > #{tolerance}s)"
       )}
    else
      :ok
    end
  end

  defp verify_signature(msg_id, timestamp, payload, secret, signatures) do
    expected =
      Enum.map(hmac_keys(secret), &compute_signature(msg_id, timestamp, payload, &1))

    matches? = fn signature -> Enum.any?(expected, &secure_compare(signature, &1)) end

    if Enum.any?(signatures, matches?) do
      :ok
    else
      {:error,
       Error.signature_verification_error(
         "No matching v1 signature found. Ensure you are passing the raw request body and the correct secret."
       )}
    end
  end

  # Mirrors `hmacKeys` in Polar's official TypeScript SDK: the full secret string,
  # plus the Base64-decoded part after `whsec_` (Standard Webhooks) when it decodes.
  defp hmac_keys(secret) do
    encoded =
      case secret do
        "whsec_" <> rest -> rest
        _ -> secret
      end

    case Base.decode64(encoded, ignore: :whitespace, padding: false) do
      {:ok, decoded} when decoded != "" -> [secret, decoded]
      _ -> [secret]
    end
  end

  # Constant-time comparison; `:crypto.hash_equals/2` requires equal sizes.
  defp secure_compare(a, b), do: byte_size(a) == byte_size(b) and :crypto.hash_equals(a, b)
end
