# File generated from our OpenAPI spec
defmodule PolarExpress.Schemas.WebhookDisputeUpdatedPayload do
  @moduledoc """
  WebhookDisputeUpdatedPayload

  Sent when the status of a dispute changes.

  **Discord & Slack support:** Basic
  """

  @typedoc """
  * `api_version`
  * `data`
  * `timestamp` - Format: date-time.
  * `type`
  """
  @type t :: %__MODULE__{}

  defstruct [:api_version, :data, :timestamp, :type]

  @schema_name "WebhookDisputeUpdatedPayload"
  def schema_name, do: @schema_name

  def __inner_types__ do
    %{
      "data" => PolarExpress.Schemas.Dispute
    }
  end

  def __date_fields__, do: [:timestamp]
end
