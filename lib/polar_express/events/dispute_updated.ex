# File generated from our OpenAPI spec
defmodule PolarExpress.Events.DisputeUpdated do
  @moduledoc """
  Webhook event for `dispute.updated`.

  Sent when the status of a dispute changes.

  **Discord & Slack support:** Basic

  The `data` field contains a `PolarExpress.Schemas.Dispute` struct.
  """

  @typedoc """
  * `type` - Always `"dispute.updated"`.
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
  def event_type, do: "dispute.updated"
end
