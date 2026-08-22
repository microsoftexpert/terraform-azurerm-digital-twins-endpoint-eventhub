# SCOPE — `terraform-azurerm-digital-twins-endpoint-eventhub`

## Design intent

Declares one Azure Digital Twins endpoint that routes events out of the twin graph to an Event Hub. An event route in
the twin graph names this endpoint, so the endpoint's name is a contract with the graph's routing configuration rather
than a private label.

This is the endpoint to reach for when events feed a stream processor, an analytics pipeline, or anything that wants
partitioned, replayable throughput rather than per-subscriber fan-out.

The endpoint is **key-based**, and here that genuinely is a provider limitation rather than a service one: Azure
Digital Twins supports managed-identity authentication for Event Hubs endpoints, but the pinned provider exposes no
identity or authentication-type field on this resource — only the two connection strings, both required. Since the
credentials cannot be avoided, the module's job is to make their **scope** the smallest thing that works: the service
needs only `send`, so the connection strings should come from a Send-only rule on the specific event hub.

## In scope

- `azurerm_digital_twins_endpoint_eventhub` — a single keystone resource named `this`.

## Out of scope / consumed by id

- The Digital Twins instance — owned by `terraform-azurerm-digital-twins-instance`, consumed by `id`.
- The Event Hubs namespace and its event hubs — owned by `terraform-azurerm-eventhub-namespace`.
- The authorization rule behind the connection strings — owned by `terraform-azurerm-eventhub-authorization-rule`.
- The dead-letter storage account and container — owned by `terraform-azurerm-storage-account`, consumed as a
  SAS-bearing URL.
- **Event routes in the twin graph.** Routes are data-plane objects; the provider models no route resource, so a route
  is created outside Terraform and refers to this endpoint by name.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `digital_twins_id` | `string` | `terraform-azurerm-digital-twins-instance` → `id` |
| `eventhub_primary_connection_string` | `string` (sensitive) | `terraform-azurerm-eventhub-authorization-rule` → `primary_connection_string` |
| `eventhub_secondary_connection_string` | `string` (sensitive) | `terraform-azurerm-eventhub-authorization-rule` → `secondary_connection_string` |
| `dead_letter_storage_secret` | `string` (sensitive) | `terraform-azurerm-storage-account` + a SAS token |

## 🔑 Required Azure RBAC Roles / Permissions

| Scope | Role / permission | Why |
|---|---|---|
| The Digital Twins instance | `Microsoft.DigitalTwins/digitalTwinsInstances/endpoints/write` — held by **Azure Digital Twins Data Owner**, or Contributor on the instance | The endpoint is a child of the instance, so this is where the write lands. |
| The Event Hubs authorization rule | `Microsoft.EventHub/namespaces/eventhubs/authorizationRules/listKeys/action` | Reading the rule's connection strings, when they are wired from the sibling module or a data source. |

The **rule itself** should carry `send` only — that is a property of the rule, not a permission of the caller, and it
bounds what a leaked connection string can do.

## Azure Prerequisites

- The **`Microsoft.DigitalTwins`** and **`Microsoft.EventHub`** resource providers registered on the subscription.
- An existing Digital Twins instance.
- An existing Event Hubs namespace and event hub.
- An authorization rule on that event hub with **`send` and nothing else**, and both of its connection strings.
- If the namespace has a firewall, **"Allow trusted Microsoft services to bypass this firewall"** enabled so Digital
  Twins can reach it.
- For dead-lettering: an existing storage account, a blob container, and a SAS token scoped to write to it.
- The caller configures the `provider "azurerm" { features {} }` block, authentication, and subscription; this module
  declares none of them.

## Emits

| Output | Description | Kind |
|---|---|---|
| `id` | The Azure Resource ID of the Digital Twins Event Hub endpoint | Passthrough |
| `name` | The endpoint name | Passthrough |
| `digital_twins_id` | The Digital Twins instance this endpoint belongs to, as the provider re-composed it from the endpoint's own Resource ID | Passthrough |
| `resource_group_name` | The resource group holding the Digital Twins instance, and therefore this endpoint | Derived |
| `digital_twins_name` | The name of the Digital Twins instance this endpoint is attached to -- the value `az dt route create -n <instance>` takes when the data-plane route that actually carries traffic is created | Derived |
| `dead_lettering_enabled` | Whether a dead-letter destination is configured | Passthrough |
| `dead_letter_blob_prefix` | The blob prefix this endpoint's dead-lettered events are written under, inside whichever container the dead-letter URL names | Derived |
| `authentication_type` | Always "KeyBased" | Derived |
| `identity_based_authentication_supported_by_azure` | Always true, and it is a recommendation against this resource | Constant |
| `credentials_are_stored_in_state` | Always true | Constant |
| `refresh_reads_no_credentials` | Always true, and the counterpart to credentials_are_stored_in_state | Constant |
| `connection_strings_tracked_from_configuration_only` | Always true | Constant |
| `primary_connection_string_is_entity_scoped` | Whether the primary connection string carries an EntityPath component, which is how an event-hub-scoped authorization rule identifies its single target hub | Passthrough |
| `secondary_connection_string_is_entity_scoped` | The same check applied to the secondary connection string | Passthrough |
| `connection_strings_differ` | Whether the primary and secondary connection strings are actually different values | Passthrough |
| `requires_event_route_to_deliver_anything` | Always true | Constant |
| `firewalled_destination_requires_trusted_service_bypass` | Always true | Constant |

The connection strings and the dead-letter URL are not emitted. They belong to the authorization rule and the storage
account rather than to this endpoint.

## Provider gotchas

- **`name` and `digital_twins_id` are force-new.** The connection strings and the dead-letter secret update in place, so
  rotating the rule's keys is not a replacement.
- **The pinned provider offers no identity-based option**, though the service supports one for this endpoint type.
  Switching an endpoint to identity-based authentication outside Terraform leaves this configuration wanting to set the
  connection strings back.
- **Both connection strings are required.** The service holds the pair so it can fail over between them without an
  endpoint update; passing the primary twice satisfies the provider and defeats that.
- **A namespace-level `RootManageSharedAccessKey` connection string satisfies the "minimum send" requirement** and
  grants far more than send — it can delete every event hub in the namespace.
- **The resource supports no `tags`.** The universal tail is `timeouts` only.
- **Deleting the endpoint does not delete the event hub** — only the routing configuration. A route still naming this
  endpoint stops delivering.
- The provider will not initialize without a caller-side `features {}` block; that belongs to the root module.

## Design decisions

- **The variable descriptions name the least-privilege source explicitly** — a Send-only rule on the specific event hub —
  because "minimum of send" is a floor the root manage key also clears, and a floor is not guidance.
- **`dead_letter_storage_secret` is validated for shape.** A container URL with no `?` carries no SAS token, so the
  service cannot write dead-lettered events and they are lost silently.
- **Dead-lettering is recommended but not defaulted**, because there is no storage account the module could invent. Its
  presence is emitted as a boolean so its absence is visible in review rather than merely unstated.
- **The connection strings are not re-emitted.** Emitting them would widen the reach of a credential that belongs to
  another resource, for no benefit to a caller who already holds it.
- Per this module suite's single-primary-resource convention, the keystone resource is named `this`. All argument facts
  are confirmed against the live provider schema.
