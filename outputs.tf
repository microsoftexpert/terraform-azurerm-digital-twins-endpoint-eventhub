output "id" {
  description = "The Azure Resource ID of the Digital Twins Event Hub endpoint. It nests beneath the Digital Twins instance, which is where write permission is needed. This is also the string `terraform import` takes."
  value       = azurerm_digital_twins_endpoint_eventhub.this.id
}

# The name is the operationally significant value: event routes in the twin graph refer to the endpoint by name, and it
# is force-new.
output "name" {
  description = "The endpoint name. Event routes in the twin graph refer to the endpoint by this name, and it is also the first path segment under the dead-letter container. Force-new: a rename replaces the endpoint and leaves every route naming the old name delivering nowhere."
  value       = azurerm_digital_twins_endpoint_eventhub.this.name
}

output "digital_twins_id" {
  description = "The Digital Twins instance this endpoint belongs to, as the provider re-composed it from the endpoint's own Resource ID. Its casing is therefore canonical even when the input was not."
  value       = azurerm_digital_twins_endpoint_eventhub.this.digital_twins_id
}

# Parsed rather than accepted as input: the endpoint has no resource-group or instance-name argument of its own, and a
# caller wiring a diagnostic setting or the dead-letter storage account usually needs both.
output "resource_group_name" {
  description = "The resource group holding the Digital Twins instance, and therefore this endpoint. The endpoint cannot live anywhere else: the provider derives its Resource ID from the instance's group, not from an argument."
  value       = try(regex("^/subscriptions/[^/]+/resourceGroups/([^/]+)/", azurerm_digital_twins_endpoint_eventhub.this.digital_twins_id)[0], null)
}

output "digital_twins_name" {
  description = "The name of the Digital Twins instance this endpoint is attached to -- the value `az dt route create -n <instance>` takes when the data-plane route that actually carries traffic is created."
  value       = try(regex("/digitalTwinsInstances/([^/]+)$", azurerm_digital_twins_endpoint_eventhub.this.digital_twins_id)[0], null)
}

# Emitted so a review can see whether undeliverable events are captured or dropped, without reading the configuration --
# and without exposing the SAS-bearing URL itself.
output "dead_lettering_enabled" {
  description = "Whether a dead-letter destination is configured. False means an event the endpoint cannot deliver is dropped with no record -- silent loss in a telemetry pipeline. True means a destination was supplied, and nothing more: no stage of plan or apply verifies that the SAS token is unexpired or able to write, so this being true is not evidence that dead-lettering works."
  # nonsensitive() is required and is safe: sensitivity is contagious in Terraform, so a boolean DERIVED from a
  # sensitive value is itself treated as sensitive and cannot be a root output unmarked. Marking it sensitive
  # instead would defeat the point of a posture flag. What this reveals is whether a secret was supplied, never
  # any part of its content.
  value = nonsensitive(var.dead_letter_storage_secret != null)
}

output "dead_letter_blob_prefix" {
  description = "The blob prefix this endpoint's dead-lettered events are written under, inside whichever container the dead-letter URL names. The full layout is \"<container>/<endpoint-name>/<year>/<month>/<day>/<hour>/<event-id>.json\", so this prefix is what a blob lifecycle or retention rule should be scoped to. Meaningful only when dead_lettering_enabled is true."
  value       = "${azurerm_digital_twins_endpoint_eventhub.this.name}/"
}

# ---------------------------------------------------------------------------------------------------------------------
# Reported facts. Each of these is consequential, invisible in the plan and in state, and not inferable from any other
# field -- which is the only reason a constant belongs in an outputs file.
# ---------------------------------------------------------------------------------------------------------------------

output "authentication_type" {
  description = "Always \"KeyBased\". The provider sets the endpoint's authentication type to key-based in every create and update payload; the value is not exposed as an argument and cannot be changed through this resource. It is worth emitting because the authentication type is not represented in Terraform state at all, so nothing else in a plan or a state file records which of the two modes this endpoint is in."
  value       = "KeyBased"
}

output "identity_based_authentication_supported_by_azure" {
  description = "Always true, and it is a recommendation against this resource. Azure Digital Twins supports identity-based authentication to Event Hubs endpoints using the instance's system- or user-assigned managed identity, with the Azure Event Hubs Data Sender role on the target hub and no connection string anywhere. Removing the credential is a stronger position than protecting it, and it is the position this resource cannot reach: the gap is in the provider, not in the service. Where the endpoint matters more than managing it in Terraform, an identity-based endpoint created outside Terraform is the better outcome -- and a plan that proposes setting connection strings back onto such an endpoint should not be applied."
  value       = true
}

output "credentials_are_stored_in_state" {
  description = "Always true. Both connection strings, and the dead-letter SAS URL if supplied, are written to Terraform state in plaintext. `sensitive = true` redacts plan and apply output; it does not encrypt state. The module emitting no secrets and secrets staying out of state are different claims, and only the first holds here. The effective control is an encrypted, access-controlled remote backend: anyone who can read state holds a live send credential for the event hub, and read access to state is therefore credential access."
  value       = true
}

output "refresh_reads_no_credentials" {
  description = "Always true, and the counterpart to credentials_are_stored_in_state. Refreshing this resource issues a single control-plane GET on the endpoint and reads no keys: it calls nothing equivalent to listKeys, and Azure obfuscates the stored secret in the response in any case. So plan access is NOT credential access for this resource -- Reader on the Digital Twins instance is enough to refresh it -- even though state access is. The two are worth keeping separate when granting pipeline permissions."
  value       = true
}

output "connection_strings_tracked_from_configuration_only" {
  description = "Always true. The provider's read never populates the connection strings from Azure, so state holds whatever the configuration supplied and Terraform can detect no drift in them. Two consequences: a key regenerated or an endpoint re-pointed outside Terraform produces no diff and no warning, delivery simply stops; and after `terraform import` the connection strings are absent from state, so the next plan proposes an in-place update to write them even though nothing changed."
  value       = true
}

output "primary_connection_string_is_entity_scoped" {
  description = "Whether the primary connection string carries an EntityPath component, which is how an event-hub-scoped authorization rule identifies its single target hub. A key-based endpoint has no separate field naming the event hub, so the entity comes only from this string; a namespace-level rule's connection string has no EntityPath and is both wider than necessary and missing the target. False is the value to investigate. Reported rather than rejected, because a hand-assembled connection string is legitimate and the module cannot verify what the rule actually grants."
  # nonsensitive() is required for the same reason as dead_lettering_enabled, and reveals only the presence of a
  # substring the credential's own scope is described by -- never any part of the key.
  value = nonsensitive(strcontains(var.eventhub_primary_connection_string, "EntityPath="))
}

output "secondary_connection_string_is_entity_scoped" {
  description = "The same check applied to the secondary connection string. It should agree with the primary, since both are expected to come from one authorization rule; a disagreement means the two strings were read from different rules, which is its own problem."
  value       = nonsensitive(strcontains(var.eventhub_secondary_connection_string, "EntityPath="))
}

output "connection_strings_differ" {
  description = "Whether the primary and secondary connection strings are actually different values. This is the only place the difference is visible: the plan redacts both, so the primary passed twice is indistinguishable from a genuine pair. False means a single key rotation will break delivery instead of being absorbed, which is the whole reason the service holds two. No validation can catch this -- a validation may only reference its own variable -- so an output is the only available check."
  value       = nonsensitive(var.eventhub_primary_connection_string != var.eventhub_secondary_connection_string)
}

output "requires_event_route_to_deliver_anything" {
  description = "Always true. An endpoint carries no traffic until an event route inside the twin graph names it. Routes are data-plane objects and the provider models no resource for them, so a successful apply here produces a healthy endpoint that delivers nothing, with no error and nothing missing from the plan. Create the route with the Digital Twins data-plane API or CLI against the endpoint's name, and remember that a destroy or a rename here silently breaks any route Terraform cannot see."
  value       = true
}

output "firewalled_destination_requires_trusted_service_bypass" {
  description = "Always true. If the target Event Hubs namespace restricts access to selected networks, Digital Twins is blocked by default and delivery fails silently -- the endpoint is created cleanly and no events arrive. The fix is to allow trusted Microsoft services to bypass the namespace firewall, and Azure requires the Digital Twins instance to carry a SYSTEM-ASSIGNED managed identity for it to be recognised as one. That identity is needed for reachability even though this key-based endpoint does not use it for authentication, which is the part usually missed."
  value       = true
}

# The connection strings and the dead-letter URL are deliberately NOT emitted, even though they are already in this
# module's state. They are live credentials, they belong to the Event Hubs authorization rule and the storage account
# rather than to this endpoint, and re-emitting them would copy them into every consuming configuration's state as well
# for no benefit to a caller who already holds them. Presence and scope are reported instead.
