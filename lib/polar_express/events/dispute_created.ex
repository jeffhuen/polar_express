# File generated from our OpenAPI spec
defmodule PolarExpress.Events.DisputeCreated do
  @moduledoc """
  Webhook event for `dispute.created`.

  Sent when a dispute is opened on a payment.

  **Discord & Slack support:** Basic

  The `data` field contains a `PolarExpress.Schemas.Dispute` struct.
  """

  @typedoc """
  * `type` - Always `"dispute.created"`.
  * `data` - The event payload. See `PolarExpress.Schemas.Dispute`.
  * `timestamp` - ISO 8601 timestamp of when the event occurred.
  """
  @type t :: %__MODULE__{
          type: String.t(),
          data: PolarExpress.Schemas.Dispute.t(),
          timestamp: String.t()
        }

  defstruct [:type, :data, :timestamp]

  @doc "Returns the event type string."
  @spec event_type() :: String.t()
  def event_type, do: "dispute.created"
end
