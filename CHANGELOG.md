# Changelog

## [Unreleased]

Targets Polar API `2027-01`, which Polar makes its Current version on 11 January 2027. Hold the 0.4.0 release until then, because Polar can change `2027-01` until it freezes the contract. Read [Upgrade to 0.4](guides/upgrading-to-0.4.md) before you update.

### Breaking

- Generate the SDK from Polar API `2027-01` and send that version in the `Polar-Version` header. 0.3 sends `2026-10`
- Remove `secret` from `WebhookEndpoint`. `WebhooksService.create_webhook_endpoint/3` and `reset_webhook_endpoint_secret/4` return `WebhookEndpointWithSecret`. Polar no longer returns the secret from any other call
- Polar rejects `nil` in update calls for fields that cannot be cleared, such as a product's `name`. Leave the key out to keep the value
- Polar rejects `EventsService.ingest_events/3` calls that use a credential for more than one organization
- Polar rejects requests that set both a Polar ID and an external ID for the same customer, member or meter
- Replace `amount` and `currency` with `amounts` on fixed discounts. `amounts` maps a currency code to an amount. This affects `CheckoutDiscountFixedOnceForeverDuration`, `CheckoutDiscountFixedRepeatDuration`, `DiscountFixedCreate`, `DiscountFixedOnceForeverDuration`, `DiscountFixedOnceForeverDurationBase`, `DiscountFixedRepeatDuration`, `DiscountFixedRepeatDurationBase`, and `DiscountUpdate`
- Replace `seat_tiers` with `tiers` on `ProductPriceSeatBased` and `ProductPriceSeatBasedCreate`. A tier has `bound` and `unit_amount` where it had `min_seats`, `max_seats`, and `price_per_seat`
- Remove `product_price_id` from `Checkout`, `CheckoutConfirmStripe`, `CheckoutPublic`, `CheckoutPublicConfirmed`, `CheckoutUpdate`, and `CheckoutUpdatePublic`
- Remove `LegacyRecurringProductPrice` from the `prices` of `Checkout`, `CheckoutLinkProduct`, `CheckoutProduct`, `CheckoutPublic`, `CheckoutPublicConfirmed`, `CustomerOrderProduct`, `CustomerProduct`, `CustomerSubscription`, `CustomerSubscriptionProduct`, `Product`, and `Subscription`. These lists hold only `ProductPrice` variants
- Create checkout links with `products` only. The spec no longer has the `product_id` and `product_price_id` forms
- Remove `recurring_interval` and `recurring_interval_count` from `ProductUpdate`. Set the interval when you create the product
- Remove `embed_hosts` from `Organization` and `OrganizationUpdate`. Use the embed host functions of `OrganizationsService`
- Remove `socials` from `Organization`, `OrganizationCreate`, and `OrganizationUpdate`
- Use `OrganizationDetailsInput` for `details` in `OrganizationCreate` and `OrganizationUpdate`. It drops `about`, `customer_acquisition`, `future_annual_revenue`, `intended_use`, and `previous_annual_revenue`
- Split `OrganizationSubscriptionSettings` into `OrganizationSubscriptionSettingsInput` and `OrganizationSubscriptionSettingsOutput`
- Remove `member_model_enabled` from `CustomerOrganizationFeatureSettings`, `OrganizationFeatureSettings`, and `OrganizationFeatureSettingsUpdate`. Remove `compass_enabled`, `disputes_enabled`, `meter_cycling_enabled`, and `wallets_enabled` from `OrganizationFeatureSettings`
- The `name` and `slug` of an organization can be `nil` in `AuthorizeOrganization`, `BenefitSubscriberOrganization`, `CheckoutOrganization`, `CustomerOrganization`, and `Organization`. `display_name` always has a value
- `credited_units` can be a float in `CustomerCustomerMeter`, `CustomerMeter`, `CustomerStateMeter`, `CustomerStateSubscriptionMeter`, `CustomerSubscriptionMeter`, and `SubscriptionMeter`
- `CustomerPortal.OrdersService.get_order/4` returns `PaymentRecoveryOrder` when you call it with a payment recovery token
- Remove 21 schema modules: `CheckoutLinkCreate`, `CheckoutLinkCreateProduct`, `CheckoutLinkCreateProductPrice`, `CheckoutPriceCreate`, `CheckoutProductCreate`, `LegacyOrganizationStatus`, `LegacyRecurringProductPrice`, `LegacyRecurringProductPriceCustom`, `LegacyRecurringProductPriceFixed`, `LicenseKeyUser`, `OrderUser`, `OrganizationDetails`, `OrganizationSocialLink`, `OrganizationSocialPlatforms`, `OrganizationSubscriptionSettings`, `ProductPriceSeatTier`, `ProductPriceSeatTiersInput`, `ProductPriceSeatTiersOutput`, `ProductPriceType`, `SeatTierType`, `SubscriptionUser`

### Added

- Add the `:api_version` option to `PolarExpress.client/2` and to every request, and document `PolarExpress.APIVersion.version/0`. The generator rejects a spec whose `info.version` is not `YYYY-MM`
- Add `route` to the telemetry metadata. It is the path template, such as `/v1/orders/{id}`, so you can group metrics by endpoint without a separate entry for each ID. Pass the `:route` option when you call `PolarExpress.Client` directly with an ID in the path
- Add 27 service functions:
  - `BenefitGrantsService`: `create_benefit_grant/3`, `revoke_benefit_grant/4`, and `update_benefit_grant/4`
  - `BenefitsService`: `get_benefit_by_external_id/4`
  - `CustomerMetersService`: `credit_customer_meter/3` and `reverse_customer_meter_credit/4`
  - `CustomerPortal.OrdersService`: `create_order/3` and `pay_order/4`
  - `MetersService`: `get_meter_by_external_id/4`
  - `OrganizationDomainsService`: `create_organization_domain/4`, `delete_organization_domain/5`, `list_organization_domains/4`, and `verify_organization_domain/5`
  - `OrganizationsService`: `add_organization_embed_hosts/4`, `get_organization_by_external_id/4`, `list_organization_embed_hosts/4`, `remove_organization_embed_host/4`, and `update_organization_by_external_id/4`
  - `PlatformWebhooksService`: `create_endpoint/3`, `delete_endpoint/4`, `get_endpoint/4`, `list_deliveries/3`, `list_endpoints/3`, `redeliver_event/4`, `reset_endpoint_secret/4`, and `update_endpoint/4`
  - `ProductsService`: `get_product_by_external_id/4`
- Add list and export filters:
  - `BenefitGrantsListBenefitGrantsParams`: `benefit_id`, `external_benefit_id`, `external_member_id`, and `member_id`
  - `BenefitsListBenefitsParams`: `catalog_id`, `catalog_status`, and `external_id`
  - `CheckoutsListCheckoutSessionsParams`: `created_after`, `created_before`, and `external_product_id`
  - `CustomFieldsListCustomFieldsParams`: `catalog_id` and `catalog_status`
  - `CustomerMetersListCustomerMetersParams`: `external_meter_id`
  - `CustomerPortal.OrdersListOrdersParams`: `status`
  - `MetersListMetersParams`: `catalog_id`, `catalog_status`, and `external_id`
  - `MetricsGetMetricsParams`: `external_product_id`
  - `OrdersExportOrdersParams`: `external_product_id`
  - `OrdersListOrdersParams`: `billing_reason`, `custom_field_slug`, `external_product_id`, and `query`
  - `OrganizationsListOrganizationsParams`: `external_id`
  - `ProductsListProductsParams`: `catalog_id`, `catalog_status`, `custom_field_slug`, `external_id`, and `meter_id`
  - `SubscriptionsListSubscriptionsParams`: `catalog_migration_id`, `external_product_id`, and `query`
  - `WebhooksListWebhookEndpointsParams`: `format`
- Create checkouts with `external_products` in place of `products`
- Add fields to existing structs:
  - `event_id`, `external_organization_id`, and `organization_id` on 44 webhook payload structs
  - `external_id` on 36 structs
  - `catalog_id` and `is_current` on 17 structs
  - `manually_granted_at` and `manually_revoked_at` on 17 benefit grant structs
  - `trial_payment_setup_required` on `CheckoutLink`, `CheckoutLinkCreateProducts`, `CheckoutLinkUpdate`, `Product`, `ProductCreateRecurring`, and `ProductUpdate`
  - `display_name` on `AuthorizeOrganization`, `BenefitSubscriberOrganization`, `CheckoutOrganization`, `CustomerOrganization`, and `Organization`
  - `billing_name` on `CustomerIndividualCreate`, `CustomerTeamCreate`, `CustomerUpdate`, and `CustomerUpdateExternalID`
  - `tax_id` on `CustomerOrder`, `CustomerOrderUpdate`, `Order`, and `OrderUpdate`
  - `external_product_id` on `CheckoutUpdate`, `CustomerStateSubscription`, and `SubscriptionUpdateBase`
  - `payment_method_types` on `CheckoutPublic`, `CheckoutPublicConfirmed`, and `CustomerOrder`
  - `prorate` on `BenefitMeterCreditCreateProperties`, `BenefitMeterCreditProperties`, and `BenefitMeterCreditSubscriberProperties`
  - `subscription_id` on `GrantedLicenseKey`, `MeterCreditedMetadata`, and `ValidatedLicenseKey`
  - `catalog_migration_id` on `MeterCreditedMetadata` and `PendingSubscriptionUpdate`
  - `currency` on `SubscriptionCreateCustomer` and `SubscriptionCreateExternalCustomer`
  - `discount_code` on `CustomerOrderUpdate` and `OrderUpdate`
  - `external_benefit_id` on `CustomerStateBenefitGrant` and `LicenseKeyValidate`
  - `minimum_units` on `ProductPriceSeatBased` and `ProductPriceSeatBasedCreate`
  - `order`, `order_id`, and `subscription` on `GrantedLicenseKey` and `ValidatedLicenseKey`
  - `tax_behavior` on `CustomerOrder` and `Order`
  - `ucp` on `CheckoutPublic` and `CheckoutPublicConfirmed`
  - `cache_read_input_tokens`, `cache_write_1h_input_tokens`, `cache_write_input_tokens`, `reasoning_output_tokens`, and `uncached_input_tokens` on `LLMMetadata`
  - `catalog_versioning_enabled`, `config_as_code_enabled`, and `reducer_unique_meters_enabled` on `OrganizationFeatureSettings`
  - `customer_invoice_prefix` on `OrganizationCreate`
  - `discount_id` and `discount_unset` on `PendingSubscriptionUpdate`
  - `evidence_requirements` on `Dispute`
  - `external_customer_id` on `LicenseKeyValidate`
  - `external_meter_id` on `CustomerStateMeter`
  - `from_meter_id` and `reason` on `MeterCreditedMetadata`
  - `maximum_units` on `ProductPriceSeatBased`
  - `external_member_id` and `member_id` on `CustomerStateBenefitGrant`
  - `payment_method_id` on `CustomerSubscription`
  - `is_payment_required`, `is_payment_setup_required`, and `payment_processor_metadata` on `CustomerOrder`
  - `has_hosted_portal`, `payment_ready`, and `payment_unavailable_reason` on `CheckoutOrganization`
  - `platform_id` on `Organization`
  - `scope` on `SubscriptionUpdateClear`
  - `exclude_free_products`, `new_trial`, and `subscription_cancellation` on `OrganizationNotificationSettings`
  - `to_meter_id` on `MeterResetMetadata`
  - `wallet` on `CardPaymentMetadata`
- Add 71 schema modules: `AlreadyActiveSubscription`, `AmbiguousExternalBenefitID`, `AmbiguousExternalMeterID`, `AmbiguousExternalOrganizationID`, `AmbiguousExternalProductID`, `BenefitGrantAlreadyExists`, `BenefitGrantCreate`, `BenefitGrantCreateExternal`, `BenefitGrantUpdate`, `BenefitManuallyGrantedEvent`, `BenefitManuallyRevokedEvent`, `BenefitUnrevokedEvent`, `CatalogStatus`, `CheckoutConfirm`, `CheckoutConfirmSharedPaymentToken`, `CheckoutCreate`, `CheckoutPaymentError`, `CheckoutProductsExternalCreate`, `CustomerMeterCreditExternalIDConflict`, `CustomerMeterCreditNotReversible`, `CustomerMeterCreditsExternalIDCreate`, `CustomerMeterCreditsIDCreate`, `CustomerOrderCreate`, `CustomerOrderPay`, `CustomerOrderPayConfirmationToken`, `CustomerOrderPayPaymentMethod`, `CustomerOrderPaySharedPaymentToken`, `CustomerOrderPayWithoutCredentials`, `DisputeEvidenceField`, `DisputeEvidenceKind`, `DisputeEvidenceRequirement`, `DisputeEvidenceSource`, `HostedPortalUnavailable`, `LicenseKeyOrder`, `LicenseKeySubscription`, `ListResource_OrganizationDomain_`, `ListResource_PlatformWebhookEndpoint_`, `ManualRetryLimitExceeded`, `OrderCreateExternal`, `OrderCreateExternalCustomer`, `OrderCreateExternalProduct`, `OrderNotEligibleForRetry`, `OrganizationDetailsInput`, `OrganizationDomain`, `OrganizationDomainAlreadyExists`, `OrganizationDomainCreate`, `OrganizationDomainRequiredBySSO`, `OrganizationDomainVerificationFailed`, `OrganizationDomainVerifiedElsewhere`, `OrganizationEmbedHosts`, `OrganizationEmbedHostsAdd`, `OrganizationPaymentUnavailableReason`, `OrganizationSubscriptionSettingsInput`, `OrganizationSubscriptionSettingsOutput`, `PaymentAlreadyInProgress`, `PaymentRecoveryOrder`, `PlatformWebhookEndpoint`, `PlatformWebhookEndpointCreate`, `PlatformWebhookEndpointUpdate`, `PlatformWebhookEndpointWithSecret`, `SSORequiresVerifiedDomain`, `SharedPaymentTokenError`, `SubscriptionCreateExternal`, `SubscriptionPendingUpdateScope`, `UCP`, `UCPCardInstrument`, `UCPLinkInstrument`, `UCPPaymentHandler`, `UCPStripeBusinessProfile`, `UCPStripePaymentHandlerConfig`, `WebhookEndpointWithSecret`

### Fixed

- Read `request_id`, in `PolarExpress.Error` and in telemetry, from the `Rndr-Id` response header, or from `CF-Ray` when Cloudflare answered before Polar. It was `nil`, because Polar does not send the `x-request-id` header it was read from. If your test stubs set `x-request-id`, set `rndr-id` instead
- Correct the metrics example in the telemetry guide, which created a separate metric for some customer IDs

## [0.3.2] - 2026-12-27

### Fixed

- Return `ProductPriceFixed` and `ProductPriceCustom` for current prices. Products, checkouts, checkout links, subscriptions and customer portal responses returned them as `LegacyRecurringProductPriceFixed` and `LegacyRecurringProductPriceCustom`, with `recurring_interval`, `type` and `legacy` set to `nil`. Prices that Polar marks as legacy still use the legacy structs. If you matched a legacy struct to handle current prices, match the current one instead ([0.3.2])
- `Error.retryable?/1` returns `true` for a 408, which the client already retried for idempotent requests ([0.3.2])

### Added

- Add `Error.retryable?/2`, which takes the HTTP method and says whether repeating the request is safe. The client retries by the same rule. `Error.retryable?/1` says only that a failure may be temporary, so do not use it to repeat a `POST` or `PATCH` ([0.3.2])
- `ListObject.auto_paging_stream` uses the path of the request that returned the page, so you can leave the path out ([0.3.2])

## [0.3.1] - 2026-12-24

No breaking changes.

### Added

- Add the `dispute.created` and `dispute.updated` webhook events. Their `data` is a `PolarExpress.Schemas.Dispute` struct instead of a plain map ([0.3.1])
- Add `id_token_signed_response_alg` to the OAuth client create and update params ([0.3.1])
- Add the `trial_ended` subscription status, the `retry_payment_alert` payment trigger, and the `catalogs:read`, `catalogs:write` and `identity_tokens:write` scopes ([0.3.1])
- Add the `RefundPaymentAlreadyRefundedByStripe` schema ([0.3.1])

### Changed

- Regenerate the SDK from the 2026-12-24 revision of the Polar `2026-10` spec. `client_id` and `client_secret` are now optional when you revoke an OAuth token, and the organization `socials` field is deprecated ([0.3.1])

### Fixed

- Keep `<placeholder>` text in generated docs, such as the order payment URL in `OrdersService` ([0.3.1])

## [0.3.0] - 2026-12-24

### Breaking

- `POST` and `PATCH` are no longer retried after a network error or a 5xx or 408 response, because Polar may already have applied them. They are retried only on a 429 with `Retry-After`. This includes `EventsService.ingest_events/3`: retry it yourself, with an `external_id` on each event ([0.3.0])
- 409 responses are no longer retried ([0.3.0])
- Retries wait for the server's `Retry-After`, up to 60 seconds each, so a rate-limited call can block for longer than before. A longer `Retry-After` returns the error without a retry ([0.3.0])
- `ListObject.auto_paging_stream/4` raises `PolarExpress.Error` when a later page fails. It used to end the stream early with no error ([0.3.0])
- `ListObject.auto_paging_stream/4` yields structs from every page. Items after the first page used to be plain maps unless you passed `resource:` ([0.3.0])
- The SDK now URL-encodes path IDs. If you encode IDs yourself, pass them raw. `nil`, `""`, `"."` and `".."` raise `ArgumentError`. A `nil` or empty ID used to request the parent path ([0.3.0])
- `server:` values other than `:production`, `:sandbox` and `nil` raise `ArgumentError` unless `base_url:` is given. They used to target production ([0.3.0])
- The `message` of a validation error is a readable string. It used to be the list of errors, which is still in `detail`. `message` is also no longer `nil` when Polar sends no message ([0.3.0])
- Remove the error types `:resource_not_found` and `:already_canceled_subscription`, which no Polar response produced. Match on `error_code`, which has Polar's error name ([0.3.0])
- `Oauth2Service.authorize/3` returns `AuthorizeResponseOrganization` for organization responses. It used to return `AuthorizeResponseUser` without the organization data ([0.3.0])
- Webhook verification fails when the secret is an empty string ([0.3.0])
- Remove the generated `PolarExpress.Resources.*` modules, which no service returned and which duplicated `PolarExpress.Schemas.*`. `PolarExpress.Resources.Event` stays ([0.3.0])
- Remove the undocumented `PolarExpress.Multipart`. The Polar API has no multipart request bodies ([0.3.0])

### Fixed

- `OAuth.token/3`, `revoke/3` and `introspect/3` send form-encoded bodies without the client's bearer token. They could not succeed before ([0.3.0])
- Webhooks signed with secrets that Polar generated on or after 8 September 2026 (Standard Webhooks signing) verify. Older secrets still work ([0.3.0])
- List and `metadata` query params are sent instead of raising ([0.3.0])
- The receipt endpoints' empty "still generating" response returns `{:ok, nil}`, not an invalid-response error ([0.3.0])
- Cursor-paginated pages report `has_next_page`, and pagination follows it ([0.3.0])
- Pagination keeps the first request's params, and starts from the requested page ([0.3.0])
- Request-body `Params` modules have their fields instead of `defstruct []`, and query param types match the spec ([0.3.0])
- Services accept `Params` structs; unset fields are not sent ([0.3.0])
- `Error.retryable?/1` returns `false` for errors with no HTTP status, other than connection errors ([0.3.0])
- `inspect/1` no longer prints the API key ([0.3.0])
- `WebhookPlug` answers 413 to an oversize body and 400 to a read error instead of crashing ([0.3.0])
- `mix polar_express.generate --clean --dry-run` no longer deletes files, a spec that fails to parse or validate leaves existing files in place, and unknown options raise ([0.3.0])

### Changed

- Send the `Polar-Version` header with the version the SDK was generated from ([0.3.0])
- `PolarExpress.Error` is an exception, so you can `raise` it ([0.3.0])
- `DateTime` query params are sent in ISO 8601 format ([0.3.0])
- `raw_request/4` and `stream_request/6` emit telemetry, and all requests emit `[:polar_express, :request, :exception]` when they raise. Events now come from `:telemetry.span/3`, so metadata includes a `telemetry_span_context` reference, which is not JSON-encodable ([0.3.0])
- `%PolarExpress.ListObject{}` has a `request` field, and later pages are fetched only when the stream reaches them ([0.3.0])
- CI checks formatting, that committed code matches the generator, Credo (now with the `ex_slop` checks), Dialyzer and `hex.audit`, on Elixir 1.19 and 1.20 ([0.3.0])

## [0.2.5] - 2026-11-17

### Fixed

- Allow `req` 0.7 and later. 0.2.4 required `req ~> 0.6.1`, which also capped it below 0.7, so an app that uses `req` 0.7 could not resolve 0.2.4. The optional `req` requirement is now `>= 0.6.1 and < 1.0.0`, which keeps the security floor ([0.2.5])

## [0.2.4] - 2026-11-17

### Changed

- **Breaking:** regenerate the SDK from the final Polar API `2026-10` spec. Polar's "Align API reference with public endpoints" change removed 12 operations from the published spec, so these functions are removed: `CustomersService.export_customers/3`, `SubscriptionsService.export_subscriptions/3`, `MetricsService.export_metrics/3`, the five metric dashboard functions (list, get, create, update, delete), the customer portal wallets service (list and get), and the customer portal order `confirm_retry_payment` and `get_order_payment_status` calls ([0.2.4])
- **Breaking:** remove about 350 schema modules that the pruned spec no longer defines, such as payouts, organization review, merchant migration, SSO connections, and Compass. `OrdersService.export_orders/3` stays ([0.2.4])
- Pin the Polar API version in `priv/openapi/API_VERSION` (`2026-10`). `scripts/sync_openapi.sh` and `scripts/sync_js.sh` read it, and `latest` selects Polar's in-development Next version ([0.2.4])
- Check that the downloaded spec's `info.version` matches the requested API version ([0.2.4])
- Run the CI build job against the committed spec instead of the newest upstream spec. Only the preview-drift job, which cannot fail the build, tracks `latest` ([0.2.4])

### Added

- Add `ProductsService.delete_product/4` ([0.2.4])
- Add `BadRequest`, `CheckoutLocked`, `CustomerBenefitGrantMember`, and `ProductNotDeletable` schemas ([0.2.4])

### Fixed

- Stop the weekly OpenAPI sync from failing on Polar's unreleased `2027-01` spec, which replaces fixed discount `amount` and `currency` with `amounts` ([0.2.4])
- Require `req ~> 0.6.1` (optional, used by the Igniter installer) for the fixes to the decompression bomb (GHSA-655f-mp8p-96gv) and multipart header injection (GHSA-px9f-whj3-246m) advisories ([0.2.4])

## [0.2.3] - 2026-09-22

### Changed

- Regenerate the SDK from Polar OpenAPI spec 2026-10: 13 new paths, 5 removed paths, 1063 schemas, 42 webhooks ([0.2.3])
- Sync the spec from versioned monorepo files. The sync resolves the latest upstream version when you pass no version ([0.2.3])
- Point parity tooling at the monorepo TypeScript SDK ([0.2.3])

### Fixed

- Quote non-identifier atoms in generated `defstruct` fields and params `@type` keys ([0.2.3])
- Match each generated resource to the schema with its own name. `Resources.Customers` described a Member ([0.2.3])
- Order schema selection deterministically across OTP versions ([0.2.3])
- Declare the `:telemetry` dependency directly ([0.2.3])

## [0.2.2] - 2026-07-03

### Fixed

- Replace dynamic API error atom conversion with an explicit Polar error type map, preserving unknown response body types in `error_code` while falling back to HTTP status for `type` ([0.2.2])
- Use an explicit OpenAPI HTTP method map in the generator instead of dynamic atom conversion ([0.2.2])

## [0.2.1] - 2026-07-03

### Changed

- Simplify generated schema/resource `t()` specs to `%__MODULE__{}` to cut recursive typespec load while preserving docs, structs, params, deserialization metadata, and service return specs ([0.2.1])

## [0.2.0] - 2026-05-22

### Changed

- **Breaking:** require explicit API keys in `PolarExpress.client/1` and `PolarExpress.client/2` instead of reading global application config ([0.2.0])
- **Breaking:** make `PolarExpress.client/0` raise with explicit credential guidance instead of building a config-backed client ([0.2.0])
- **Breaking:** require applications to supervise the default Finch pool explicitly with `PolarExpress.child_spec/1` or pass a custom `:finch` pool ([0.2.0])
- **Breaking:** require `PolarExpress.WebhookPlug` to receive an explicit `:secret` instead of reading `:webhook_secret` from global application config ([0.2.0])
- Return raw response maps from CSV export service functions instead of JSON-decoding export bodies ([0.2.0])
- Resolve polymorphic response variants only when raw JSON keys identify exactly one variant ([0.2.0])

### Added

- Add `PolarExpress.child_spec/1` for supervising the default `PolarExpress.Finch` pool ([0.2.0])
- Add public `response_data` and `raw_response` response types on `PolarExpress.Client` ([0.2.0])
- Add `:invalid_response_error` for successful HTTP responses with invalid JSON bodies ([0.2.0])
- Add ExSlop to the Credo quality gate for generated-code slop checks ([0.2.0])

### Removed

- **Breaking:** remove the auto-started `PolarExpress.Application` callback from package startup ([0.2.0])

### Fixed

- Fix `Client.request/4` to report non-JSON `2xx` responses as errors instead of ambiguous `%{"raw" => body}` successes ([0.2.0])
- Fix `Client.request/4` specs to include `nil` for `204 No Content` responses ([0.2.0])
- Fix `Client.raw_request/4` to return `PolarExpress.Error` for non-`2xx` API responses ([0.2.0])
- Tighten `Deserializer.cast/2` specs so Dialyzer can detect request return-shape mismatches ([0.2.0])
- Generate `Client.raw_request/4` calls for OpenAPI operations that return non-JSON success bodies ([0.2.0])

## [0.1.6] - 2026-04-16

### Changed

- Split customer schemas into individual and team variants for reads, creates, and state responses ([`7d439c2`])
- Rename generated `OwnerCreate` and `ListResource_` schemas to match the latest OpenAPI names ([`7d439c2`])
- Expand generated `presentment_currency` enum values from the latest OpenAPI spec ([`7d439c2`])

### Added

- Add customer-portal email-change endpoints, members external-id lookups, metrics dashboards, and metrics export support ([`7d439c2`])
- Add generated subscription update, order voided, payment failure, organization legal-entity, meter, seat-tier, tax, and settings schemas ([`7d439c2`])
- Add expanded generated API coverage for benefits, custom fields, discounts, events, meters, organizations, and subscriptions ([`7d439c2`])

### Fixed

- Fix generated schema property merging across `oneOf` and `anyOf` branches ([`dc300f2`])
- Add `rustyjson` to Dialyzer PLT applications so analysis can run cleanly ([`66d43a5`])

## [0.1.5] - 2026-03-03

### Changed

- Sync the generated SDK with Polar's multi-currency OpenAPI update ([`4b19808`])
- Decouple client and deserializer tests from generated schemas using stable fixtures ([`f7d11a7`])

### Added

- Add the `membersessions` JavaScript SDK parity alias while it is absent from the public OpenAPI spec ([`4b19808`])

### Fixed

- Fix CI failures from upstream removal of `CustomerWithMembers` and `ProductPriceSeatBased.recurring_interval` ([`f7d11a7`])

## [0.1.4] - 2026-02-17

### Changed

- Exclude the code generator and `mix polar_express.generate` task from the Hex package ([`42f4650`])
- Make `rustyjson` a dev/test-only dependency after excluding generator code from the package ([`46c322f`])

## [0.1.3] - 2026-02-16

### Fixed

- Use `String.to_existing_atom/1` for API error type parsing to prevent atom table exhaustion from unexpected error types ([`b719873`])

## [0.1.2] - 2026-02-12

### Added

- Add generated `oneOf`, `anyOf`, `prefixItems`, typed-map, polymorphic, and nested-array support ([`0d0e648`])
- Add missing generated `CustomerPortalOAuthAccount` schema support for `oauth_accounts` fields ([`0d0e648`])

### Fixed

- Fix generated enum modules so large value lists are not truncated ([`0d0e648`])
- Fix compiler warnings in generator logic ([`0d0e648`])

## [0.1.1] - 2026-02-11

### Changed

- Wire webhook event deserialization through the generated `EventTypes` registry ([`dd54197`])
- Add typed modules and typed event `data` fields for generated webhook events ([`dd54197`])

### Removed

- Remove unused Stripe-derived registry and generator code from the Polar SDK ([`dd54197`])

### Fixed

- Fix Standard Webhooks verification behavior in webhook handling ([`c4e7f55`])
- Fix package metadata issues that prevented Hex publication ([`430c39a`])
- Fix CI to call `mix polar_express.generate` instead of the old task name ([`0df0843`])
- Fix generator paths that still emitted registry files under `lib/stripe/` ([`dd54197`])

## [0.1.0] - 2026-02-11

_Initial release._

### Added

- Add generated Polar API services, resources, params, schemas, and event modules with JavaScript SDK parity ([`693a87e`])
- Add list pagination, raw requests, streaming requests, retries, telemetry, OAuth, webhooks, and test stubs ([`693a87e`])
- Add Finch-backed HTTP client and RustyJSON-backed JSON decoding ([`693a87e`])

[0.3.2]: https://github.com/jeffhuen/polar_express/compare/0.3.1...0.3.2
[0.3.1]: https://github.com/jeffhuen/polar_express/compare/0.3.0...0.3.1
[0.3.0]: https://github.com/jeffhuen/polar_express/compare/0.2.5...0.3.0
[0.2.5]: https://github.com/jeffhuen/polar_express/compare/0.2.4...0.2.5
[0.2.4]: https://github.com/jeffhuen/polar_express/compare/0.2.3...0.2.4
[0.2.3]: https://github.com/jeffhuen/polar_express/compare/0.2.2...0.2.3
[0.2.1]: https://github.com/jeffhuen/polar_express/compare/0.2.0...0.2.1
[0.2.0]: https://github.com/jeffhuen/polar_express/compare/66d43a5...HEAD
[0.1.6]: https://github.com/jeffhuen/polar_express/commit/7d439c227951918e05277783dc55c7f5ab1b1359
[0.1.5]: https://github.com/jeffhuen/polar_express/commit/4b198081298905870f66c02cd8d7458a99a2083b
[0.1.4]: https://github.com/jeffhuen/polar_express/commit/42f4650a6585964d8e0028bdede8ed214a076508
[0.1.3]: https://github.com/jeffhuen/polar_express/commit/b719873300d4820887070d3339f7709a435f6991
[0.1.2]: https://github.com/jeffhuen/polar_express/commit/0d0e648d23ecda40ad629f2dad17ec24d063eee8
[0.1.1]: https://github.com/jeffhuen/polar_express/commit/dd541976cd373f48056de1790f975e8754eabeab
[0.1.0]: https://github.com/jeffhuen/polar_express/commit/693a87efc6e2cc967c328c594982c3d3c849345d
[`7d439c2`]: https://github.com/jeffhuen/polar_express/commit/7d439c227951918e05277783dc55c7f5ab1b1359
[`dc300f2`]: https://github.com/jeffhuen/polar_express/commit/dc300f26689f3a29b5040c6d3b226c0790ce1a96
[`66d43a5`]: https://github.com/jeffhuen/polar_express/commit/66d43a5e8fe9b3d33b083fe47f0d6a486844d29a
[`4b19808`]: https://github.com/jeffhuen/polar_express/commit/4b198081298905870f66c02cd8d7458a99a2083b
[`f7d11a7`]: https://github.com/jeffhuen/polar_express/commit/f7d11a72cbae1e1cc11fb7ec77db90f134a423d5
[`42f4650`]: https://github.com/jeffhuen/polar_express/commit/42f4650a6585964d8e0028bdede8ed214a076508
[`46c322f`]: https://github.com/jeffhuen/polar_express/commit/46c322f9577c77c64dc020177204677db89f93bf
[`b719873`]: https://github.com/jeffhuen/polar_express/commit/b719873300d4820887070d3339f7709a435f6991
[`0d0e648`]: https://github.com/jeffhuen/polar_express/commit/0d0e648d23ecda40ad629f2dad17ec24d063eee8
[`dd54197`]: https://github.com/jeffhuen/polar_express/commit/dd541976cd373f48056de1790f975e8754eabeab
[`c4e7f55`]: https://github.com/jeffhuen/polar_express/commit/c4e7f55f93b03af26e3eb73a01c098e0a0300604
[`430c39a`]: https://github.com/jeffhuen/polar_express/commit/430c39a8d429f2850750bfaf179588a2716204ac
[`0df0843`]: https://github.com/jeffhuen/polar_express/commit/0df0843f1c8bd284150574686d4e1f34bb7e86d0
[`693a87e`]: https://github.com/jeffhuen/polar_express/commit/693a87efc6e2cc967c328c594982c3d3c849345d
