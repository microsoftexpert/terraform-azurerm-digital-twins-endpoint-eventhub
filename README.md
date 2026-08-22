# ☁️ Azure **Digital Twins Event Hub Endpoint** Terraform Module

> Routes events out of an Azure Digital Twins graph to an Event Hub (`azurerm_digital_twins_endpoint_eventhub`), with the connection strings scoped to send and nothing else. Targets `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC?logo=terraform)](https://developer.hashicorp.com/terraform)
[![Provider](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub)
[![Type](https://img.shields.io/badge/type-standalone-8957E5)](https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub)
[![Resources](https://img.shields.io/badge/1%20resource%20%2F%201%20block-2E7D32)](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/digital_twins_endpoint_eventhub)

## 🧩 Overview

- 📤 Declares one Digital Twins endpoint targeting an Event Hub, as a keystone resource named `this`.
- 🎯 **The endpoint for throughput.** Choose it when events feed a stream processor or an analytics pipeline that wants partitioned, replayable ingestion rather than per-subscriber fan-out.
- 🔑 **Key-based, and here that *is* a provider limitation.** Azure Digital Twins supports managed-identity authentication for Event Hubs endpoints, but the pinned provider exposes no identity or authentication-type field on this resource — only the two connection strings, both required.
- 🪜 **So the module's job is scope, not avoidance.** The service needs a *minimum* of `send`, which the namespace's root manage key also clears; the variable descriptions name the right source instead — a Send-only rule on the specific event hub.
- 🪤 Validates the dead-letter URL for shape: a container URL with no SAS token means dead-lettering silently does nothing.
- 🚫 Emits no credentials, and does not re-emit the ones it was given.

> 💡 **Why it matters:** "Minimum of `send`" is a floor, not guidance — and the easiest string to reach for, `RootManageSharedAccessKey`, clears that floor while also being able to delete every event hub in the namespace. Since the provider gives you no way to drop the credential entirely, the only lever left is how narrow it is. That is what this module documents and what a reviewer should check.

## ❤️ Support this project

If this module saves you time, please consider supporting its continued development:

- ⭐ **Star** the repository on GitHub.
- 🤝 Connect on **LinkedIn**: [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee**: [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

---

## 🗺️ Where this fits in the family

```mermaid
flowchart LR
  rg["terraform-azurerm-resource-group"]
  uai["terraform-azurerm-user-assigned-identity: optional, via identity_ids"]
  dt["terraform-azurerm-digital-twins-instance: the family keystone, owns the system-assigned identity"]
  eg["terraform-azurerm-digital-twins-endpoint-eventgrid: KEY-BASED, no identity option EXISTS"]
  eh["terraform-azurerm-digital-twins-endpoint-eventhub: KEY-BASED, provider gap only"]
  sb["terraform-azurerm-digital-twins-endpoint-servicebus: KEY-BASED, provider gap only, TOPIC not queue"]
  ts["terraform-azurerm-digital-twins-time-series-database-connection: IDENTITY-BASED, no secrets at all"]
  egt["terraform-azurerm-eventgrid-topic: keys read via a data source, the module does not emit them"]
  ehar["terraform-azurerm-eventhub-authorization-rule: SEND only"]
  sbar["terraform-azurerm-servicebus-topic-authorization-rule: SEND only"]
  ehns["terraform-azurerm-eventhub-namespace: the hop for data history"]
  kc["terraform-azurerm-kusto-cluster"]
  kd["terraform-azurerm-kusto-database: must already exist, the table is created FOR you"]
  sa["terraform-azurerm-storage-account: dead-letter container plus a SAS token"]
  ra["terraform-azurerm-role-assignments: grants the DT identity its roles, reducible after setup"]
  routes["event routes in the twin graph: DATA PLANE, name the endpoint, not modelled by Terraform"]

  rg -->|"resource_group_name, location"| dt
  uai -->|"identity_ids"| dt
  dt -->|"id, BY ID"| eg
  dt -->|"id, BY ID"| eh
  dt -->|"id, BY ID"| sb
  dt -->|"id, BY ID"| ts
  egt -->|"endpoint URL plus TWO access keys"| eg
  ehar -->|"two connection strings"| eh
  sbar -->|"two connection strings"| sb
  ehns -->|"id, name, and an sb:// URI you COMPOSE"| ts
  kc -->|"id plus uri"| ts
  kd -->|"name"| ts
  sa -->|"dead_letter_storage_secret"| eg
  sa -->|"dead_letter_storage_secret"| eh
  sa -->|"dead_letter_storage_secret"| sb
  dt -->|"identity_principal_id"| ra
  ra -->|"Event Hubs Data Owner, Kusto Contributor, database Admin"| ts
  eg -->|"name"| routes
  eh -->|"name"| routes
  sb -->|"name"| routes

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#001f3f,color:#fff;
  classDef sib fill:#eef2f7,stroke:#b8c4d0,color:#1b1b1b;
  class dt keystone;
  class eg,eh,sb,ts me;
  class rg,uai,egt,ehar,sbar,ehns,kc,kd,sa,ra,routes sib;
```

## 🧬 What this module builds

```mermaid
flowchart TB
  why["WHY KEY-BASED: the SERVICE supports managed identity for Event Hubs endpoints, but the pinned provider exposes no identity field. This one IS a provider gap."]
  lever["so the only least-privilege lever left is the SCOPE of the rule behind the connection strings"]
  send["the service needs SEND and nothing more"]
  rule["use terraform-azurerm-eventhub-authorization-rule with send true, listen and manage false: one event hub only"]
  root["do NOT pass RootManageSharedAccessKey: it CLEARS the minimum-send bar and can delete every event hub in the namespace"]
  drift["if someone switches the endpoint to identity-based outside Terraform, this config wants to set the connection strings BACK"]
  cs["eventhub_primary_connection_string plus secondary: BOTH required and SENSITIVE in the provider schema, updatable so rotation is in-place"]
  pair["pass the GENUINE secondary: the pair exists so the service can absorb a rotation"]
  dl["dead_letter_storage_secret: optional, a blob URL WITH a SAS token"]
  dlwhy["without it an undeliverable event is DROPPED with no record: silent loss"]
  dlval["validated for shape: no question mark means no SAS token means dead-lettering silently does nothing"]
  fw["if the namespace has a firewall, allow trusted Microsoft services to bypass it"]
  fn["name and digital_twins_id are FORCE-NEW, everything else updates in place"]
  notags["no tags on this resource type, so the tail is timeouts only"]
  this["terraform-azurerm-digital-twins-endpoint-eventhub"]
  res["azurerm_digital_twins_endpoint_eventhub.this"]
  out["outputs: id, name which event routes refer to, and dead_lettering_enabled. NO credentials re-emitted."]

  why -->|"read this first"| lever
  lever -->|"how"| send
  send -->|"in practice"| rule
  root -->|"the trap"| rule
  rule -->|"feeds"| cs
  drift -->|"one-way door"| why
  cs -->|"required"| this
  pair -->|"do not pass primary twice"| cs
  dl -->|"strongly recommended"| this
  dlwhy -->|"the cost of omitting"| dl
  dlval -->|"caught at plan"| dl
  fw -->|"reachability"| this
  fn -->|"lifecycle"| this
  notags -->|"universal tail"| this
  this -->|"creates"| res
  res -->|"emits"| out

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#001f3f,color:#fff;
  classDef sib fill:#eef2f7,stroke:#b8c4d0,color:#1b1b1b;
  class this me;
  class res keystone;
  class why,lever,send,rule,root,drift,cs,pair,dl,dlwhy,dlval,fw,fn,notags,out sib;
```

**Resource inventory**

| Resource | Count | Notes |
|---|---|---|
| `azurerm_digital_twins_endpoint_eventhub.this` | 1 | The keystone. A child of the Digital Twins instance; supports no tags, so the universal tail is `timeouts` only. |

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/azurerm` | `~> 4.0` |
| Provider block | **None in this module.** The caller configures `provider "azurerm"`, including the mandatory `features {}` block, and supplies authentication. |

**Schema notes that bite** — confirmed against the live provider schema:

- **`name` and `digital_twins_id` are force-new.** The connection strings and the dead-letter secret update in place, so rotating the rule's keys is not a replacement.
- **No identity or authentication-type field exists on this resource** in the pinned provider, though the service supports identity-based Event Hubs endpoints. Switching one outside Terraform leaves this configuration wanting to set the connection strings back.
- **Both connection strings are required**, and both are marked sensitive by the provider. The service holds the pair so it can fail over between them without an endpoint update.
- **The SERVICE requires a minimum of `send`** — the provider only documents it and validates nothing beyond non-empty, so this is a runtime floor, not a plan-time one. `RootManageSharedAccessKey` clears it while granting far more.
- **No `tags`.** The universal tail is `timeouts` only.
- **The endpoint's Resource ID nests beneath the Digital Twins instance**, which is where the caller needs write permission — not on the Event Hubs namespace.
- **The provider models no event-route resource.** Routes are data-plane objects created outside Terraform, and they refer to this endpoint by name.

## 🔑 Required Azure RBAC Roles / Permissions

Least privilege, at the smallest scope that works:

| Scope | Role / permission | Why |
|---|---|---|
| The Digital Twins instance | `Microsoft.DigitalTwins/digitalTwinsInstances/endpoints/write` — held by **Azure Digital Twins Data Owner**, or Contributor on the instance | The endpoint is a child of the instance, so this is where the write lands. |
| The Event Hubs authorization rule | `Microsoft.EventHub/namespaces/eventhubs/authorizationRules/listKeys/action` | Reading the rule's connection strings, whether from the sibling module or a data source. |

> ⚠️ Distinguish these from the **rule's own permissions**. The caller needs to *read* the rule; the rule itself should carry `send` and nothing else. That second part is what bounds a leaked connection string, and it is not an RBAC role — it is a property of the rule.

## Azure Prerequisites

- The **`Microsoft.DigitalTwins`** and **`Microsoft.EventHub`** resource providers registered on the subscription.
- An existing **Digital Twins instance**.
- An existing **Event Hubs namespace and event hub**.
- An **authorization rule on that event hub with `send` and nothing else**, and both of its connection strings.
- If the namespace has a firewall, **"Allow trusted Microsoft services to bypass this firewall"** enabled so Digital Twins can reach it.
- For dead-lettering: an existing storage account, a blob container, and a SAS token that can write to it.
- 🔴 **A system-assigned managed identity IS needed on the instance whenever the destination namespace is firewalled** — not for authentication, but for reachability. The provider hardcodes key-based authentication, so the identity is never used to authenticate this endpoint. But Microsoft is explicit that the trusted-service bypass above depends on one: *"Your Azure Digital Twins instance must use a system-assigned managed identity. This allows other services to find your instance as a trusted Microsoft service"*, and the identity must additionally hold the destination's Data Sender role. Without the identity, enabling *Allow trusted Microsoft services to bypass this firewall* achieves nothing and delivery fails silently. The end-to-end example sets `identity = { type = "SystemAssigned" }` for this reason.

## 📁 Module Structure

```
terraform-azurerm-digital-twins-endpoint-eventhub/
├── providers.tf   # required_version + the pinned azurerm provider. No provider block.
├── variables.tf   # name, digital_twins_id, both connection strings, dead_letter_storage_secret, timeouts
├── main.tf        # the keystone azurerm_digital_twins_endpoint_eventhub.this
├── outputs.tf     # id, name, digital_twins_id, dead_lettering_enabled
├── README.md      # this document
├── SCOPE.md       # the cross-module contract
├── LICENSE        # MIT
└── .gitignore
```

## ⚙️ Quick Start

```hcl
provider "azurerm" {
  features {}
}

module "dt_endpoint_eventhub" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub.git?ref=v1.0.0"

  name             = "eventhub-out"
  digital_twins_id = module.dt.id

  eventhub_primary_connection_string   = module.eh_send_rule.primary_connection_string
  eventhub_secondary_connection_string = module.eh_send_rule.secondary_connection_string
}
```

> ℹ️ The caller configures the provider, its authentication, and the mandatory `features {}` block. This module declares none of them.

> 🔒 `module.eh_send_rule` is a Send-only authorization rule on one event hub — see example 2. That is the difference between a leaked key that can publish and one that can delete the namespace's entities.

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `digital_twins_id` | `string` | `terraform-azurerm-digital-twins-instance` → `id` |
| `eventhub_primary_connection_string` | `string` 🔒 | `terraform-azurerm-eventhub-authorization-rule` → `primary_connection_string` |
| `eventhub_secondary_connection_string` | `string` 🔒 | `terraform-azurerm-eventhub-authorization-rule` → `secondary_connection_string` |
| `dead_letter_storage_secret` | `string` 🔒 | `terraform-azurerm-storage-account` + a SAS token |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | The endpoint's Resource ID, nested beneath the instance. | imports, state reading |
| `name` | The endpoint name an event route refers to. Force-new. | event-route configuration |
| `digital_twins_id` | The instance this endpoint belongs to. | review |
| `dead_lettering_enabled` | Derived boolean — `false` means undeliverable events are dropped. | policy checks, review |

## 📚 Example Library

Values these examples reference but do not create are declared inputs:

```hcl
variable "eventgrid_topic_primary_access_key" {
  description = "eventgrid topic primary access key of an existing resource these examples reference."
  type        = string
  sensitive   = true
}

variable "eventgrid_topic_secondary_access_key" {
  description = "eventgrid topic secondary access key of an existing resource these examples reference."
  type        = string
  sensitive   = true
}
```

The examples below reference existing resources by ID or name rather than creating them; this module owns only
its own resource. Those references are declared inputs:

```hcl
variable "ehns_root_rule_primary_connection_string" {
  description = "primary connection string of an existing ehns root rule that these examples reference but do not create."
  type        = string
}

variable "digital_twins_id" {
  description = "resource id of an existing Digital Twins instance, for the examples that do not create one."
  type        = string
}

variable "eventhub_primary_connection_string" {
  description = "primary connection string of an existing send-only event hub rule."
  type        = string
  sensitive   = true
}

variable "eventhub_secondary_connection_string" {
  description = "secondary connection string of the same rule."
  type        = string
  sensitive   = true
}
```

<details><summary><strong>1 · The minimal call</strong></summary>

```hcl
module "dt_endpoint_eventhub" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub.git?ref=v1.0.0"

  name             = "eventhub-out"
  digital_twins_id = module.dt.id

  eventhub_primary_connection_string   = module.eh_send_rule.primary_connection_string
  eventhub_secondary_connection_string = module.eh_send_rule.secondary_connection_string
}
```

> ℹ️ There is no `identity` argument to reach for. The service supports one for this endpoint type; the pinned provider does not expose it.
</details>

<details><summary><strong>2 · The Send-only rule — the whole point</strong></summary>

```hcl
module "eh_send_rule" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-eventhub-authorization-rule.git?ref=v1.0.0"

  name                = "dt-endpoint-send"
  resource_group_name = module.rg.name
  namespace_name      = module.ehns.name
  eventhub_name       = module.ehns.eventhub_names["twins"]

  send = true
  # listen and manage stay false
}
```

> 🔒 This rule is scoped to **one event hub** and can do **one thing**. A leaked connection string can publish events to that hub and nothing else — no reading the stream back, no touching other hubs, no deleting anything.

> 💡 Since the provider gives you no way to avoid holding a credential here, making the credential boring is the entire available mitigation.
</details>

<details><summary><strong>3 · What not to pass</strong></summary>

```hcl
# ❌ Satisfies "minimum of send". Also able to delete every event hub in the namespace.
eventhub_primary_connection_string = var.ehns_root_rule_primary_connection_string
```

> ⚠️ `RootManageSharedAccessKey` and any namespace-scoped `manage` rule clear the documented floor while granting orders of magnitude more than the endpoint uses. It is the easiest string to reach for and the one worth a review comment every time.

> ✅ **The module now rejects the specific case this example names.** A connection string does not carry its rule's *rights*, so no check can prove a string is send-only. But it does carry the rule's **name** — `SharedAccessKeyName=RootManageSharedAccessKey` — and that is the one value worth refusing outright, so a validation does, with a message telling you to treat the key as compromised and reissue it. Anything beyond that name remains documentation-and-review territory.
</details>

<details><summary><strong>4 · Adding dead-lettering (do this)</strong></summary>

```hcl
module "dt_endpoint_eventhub" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub.git?ref=v1.0.0"

  name             = "eventhub-out"
  digital_twins_id = module.dt.id

  eventhub_primary_connection_string   = module.eh_send_rule.primary_connection_string
  eventhub_secondary_connection_string = module.eh_send_rule.secondary_connection_string

  # NOTE: no "?" before the SAS -- the sas attribute already begins with it.
  dead_letter_storage_secret = "https://sttwinsdl.blob.core.windows.net/deadletter${data.azurerm_storage_account_blob_container_sas.dl.sas}"
}
```

> ⚠️ Without this, an event the endpoint cannot deliver — after the service's own retries — is **dropped with no record**. Nothing raises an alarm.

> 💡 It is not defaulted because there is no storage account the module could invent. `dead_lettering_enabled` is emitted so its absence is visible in review rather than merely unstated.
</details>

<details><summary><strong>5 · The dead-letter URL must carry a SAS token</strong></summary>

```hcl
# ❌ Rejected at plan — no "?" means no SAS token.
dead_letter_storage_secret = "https://sttwinsdl.blob.core.windows.net/deadletter"
```

```text
Error: Invalid value for variable

  dead_letter_storage_secret must be an HTTPS blob container URL that includes a
  SAS query string, e.g. "https://<account>.blob.core.windows.net/<container>?<SASToken>".
  A container URL with no "?" carries no SAS token, so the service cannot write
  dead-lettered events and they are dropped silently.
```

> 💡 Worth catching at plan time precisely because the failure is silent: the service accepts a tokenless URL, the endpoint reports healthy, and dead-lettering does nothing.

> ⚠️ The validation cannot check that the SAS is valid or unexpired. An expiring token is the same silence arriving later.
</details>

<details><summary><strong>6 · Rotating the rule's keys</strong></summary>

```text
# Regenerate the rule's primary key, then re-run:
  ~ eventhub_primary_connection_string = (sensitive value)
Plan: 0 to add, 1 to change, 0 to destroy.
```

> 💡 An in-place update, not a replacement — the connection strings are not force-new. The endpoint keeps delivering throughout, which is why the service holds a pair.

> ⚠️ Rotate one key at a time, applying in between. Regenerating both before an apply breaks delivery in the gap.
</details>

<details><summary><strong>7 · Pass the genuine secondary</strong></summary>

```hcl
# ❌ Accepted by the provider, and wrong.
eventhub_primary_connection_string   = module.eh_send_rule.primary_connection_string
eventhub_secondary_connection_string = module.eh_send_rule.primary_connection_string
```

> ✅ **This is now caught** — the `connection_strings_differ` output reports it, because a `validation {}` cannot: a condition may only reference its own variable, so no single variable can compare the two. The pair exists so the service can absorb a single rotation; with the primary passed twice, a rotation breaks delivery instead of being absorbed.
</details>

<details><summary><strong>8 · A namespace firewall needs the trusted-services bypass</strong></summary>

```hcl
module "ehns" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-eventhub-namespace.git?ref=v1.0.0"

  name                = "ehns-twins-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  sku                 = "Standard"

  network_rulesets = {
    default_action                 = "Deny"
    trusted_service_access_enabled = true # Digital Twins reaches the namespace as a trusted service
  }
}
```

> ⚠️ With `default_action = "Deny"` and the bypass off, the endpoint is created successfully and then silently fails to deliver. The resource exists, the plan is clean, and no events arrive — one of the more time-consuming ways to lose an afternoon.

> 🔒 Note this is the correct shape rather than a relaxation: the namespace still denies everything else. The bypass admits a first-party service, not the internet.
</details>

<details><summary><strong>9 · Event Hubs or Event Grid — choosing per route</strong></summary>

```hcl
module "dt_endpoint_eventhub" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub.git?ref=v1.0.0"

  name             = "eventhub-analytics" # high-throughput ingestion
  digital_twins_id = module.dt.id
  eventhub_primary_connection_string = var.eventhub_primary_connection_string
  eventhub_secondary_connection_string = var.eventhub_secondary_connection_string
}

module "dt_endpoint_eventgrid" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventgrid.git?ref=v1.0.0"

  name             = "eventgrid-notifications" # event-driven fan-out
  digital_twins_id = module.dt.id
  eventgrid_topic_endpoint     = "https://egt-twins.eastus-1.eventgrid.azure.net/api/events"
  eventgrid_topic_primary_access_key = var.eventgrid_topic_primary_access_key
  eventgrid_topic_secondary_access_key = var.eventgrid_topic_secondary_access_key
}
```

> 💡 An instance carries several endpoints and routes choose between them by filter. Event Hubs gives partitioned, replayable throughput for analytics; Event Grid gives subscriber fan-out for notifications. Having both and routing by event type is the normal shape, not an edge case.

> ℹ️ One practical difference worth knowing: the Event Grid endpoint has no identity-based option at the *service* level, while this one is only waiting on the provider.
</details>

<details><summary><strong>10 · The endpoint name is a contract with the twin graph</strong></summary>

```hcl
module "dt_endpoint_eventhub" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub.git?ref=v1.0.0"

  name = "eventhub-out" # an event route names THIS string
  digital_twins_id             = var.digital_twins_id
  eventhub_primary_connection_string = var.eventhub_primary_connection_string
  eventhub_secondary_connection_string = var.eventhub_secondary_connection_string
}
```

```text
# The route, created outside Terraform — the provider models no route resource:
az dt route create -n adt-twins-prod --route-name to-eventhub \
  --endpoint-name eventhub-out --filter "type = 'Microsoft.DigitalTwins.Twin.Update'"
```

> ⚠️ `name` is force-new, and a route pointing at the old name stops delivering the moment the endpoint is replaced. Treat it as fixed once routes exist.

> ℹ️ Routes are data-plane objects. Terraform creates the endpoint; something else points traffic at it. That boundary is why `name` is emitted as an output.
</details>

<details><summary><strong>11 · Identity-based drift, if someone switches it outside Terraform</strong></summary>

```text
# After switching the endpoint to identity-based authentication in the portal:
  ~ eventhub_primary_connection_string   = (sensitive value)
  ~ eventhub_secondary_connection_string = (sensitive value)
```

> ⚠️ Terraform will try to put the connection strings back, because that is the only shape this resource can express. Applying reverts the improvement.

> 💡 If you want an identity-based endpoint, manage that endpoint outside Terraform for now rather than fighting the plan — and revisit when the provider exposes the field. Do not "fix" the diff by applying it.
</details>

<details><summary><strong>12 · Reading the posture in review</strong></summary>

```hcl
output "dt_routing_posture" {
  value = {
    endpoint      = module.dt_endpoint_eventhub.name
    dead_lettered = module.dt_endpoint_eventhub.dead_lettering_enabled # expect true
    instance      = module.dt_endpoint_eventhub.digital_twins_id
  }
}
```

> 💡 `dead_lettering_enabled` is a derived boolean rather than the URL itself, so the posture is reviewable without exposing a SAS token. `false` is the value to fix.

> ⚠️ What this output **cannot** show you is the one thing that matters most: whether the credential is send-only. `terraform-azurerm-eventhub-authorization-rule` emits its keys and connection strings but not its `listen` / `send` / `manage` flags, so the rule's *configuration* is the reviewable surface — read the module call, not an output.

> ℹ️ `dead_lettering_enabled` needs `nonsensitive()` internally, because sensitivity is contagious in Terraform and the boolean derives from a sensitive value. It reveals whether a secret was supplied, never any of its content.
</details>

<details><summary><strong>13 · Destroying the endpoint is route-visible</strong></summary>

```text
# module.dt_endpoint_eventhub.azurerm_digital_twins_endpoint_eventhub.this will be destroyed
```

> ⚠️ The event hub survives — only the routing configuration goes. But any route in the twin graph still naming this endpoint stops delivering, and because routes are not in Terraform's state, nothing in the plan tells you which ones.

> 💡 Remove or re-point the routes first, then the endpoint.
</details>

<details><summary><strong>14 · 🏗️ End-to-end composition</strong></summary>

```hcl
provider "azurerm" {
  features {}
}

module "rg" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"

  name     = "rg-twins-prod"
  location = "eastus"
}

# 1 · The twin graph.
module "dt" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-instance.git?ref=v1.0.0"

  name                = "adt-twins-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location

  identity = {
    type = "SystemAssigned"
  }
}

# 2 · The namespace and hub events land in. Deny by default, trusted services allowed.
module "ehns" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-eventhub-namespace.git?ref=v1.0.0"

  name                = "ehns-twins-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  sku                 = "Standard"

  event_hubs = {
    twins = {
      name              = "twins" # required: that module declares it with no optional()
      partition_count   = 4
      message_retention = 7
    }
  }

  network_rulesets = {
    default_action                 = "Deny"
    trusted_service_access_enabled = true
  }
}

# 3 · A credential that can only publish, to only this hub.
module "eh_send_rule" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-eventhub-authorization-rule.git?ref=v1.0.0"

  name                = "dt-endpoint-send"
  resource_group_name = module.rg.name
  namespace_name      = module.ehns.name
  eventhub_name       = module.ehns.eventhub_names["twins"]

  send = true
}

# 4 · Somewhere for undeliverable events to land.
module "st_dl" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-storage-account.git?ref=v1.0.0"

  name                = "sttwinsdlprod"
  resource_group_name = module.rg.name
  location            = module.rg.location

  containers = {
    deadletter = {}
  }
}

# The storage-account module does not emit a connection string — it emits no secrets — so read it.
data "azurerm_storage_account" "dl" {
  name                = module.st_dl.name
  resource_group_name = module.rg.name
}

data "azurerm_storage_account_blob_container_sas" "dl" {
  connection_string = data.azurerm_storage_account.dl.primary_connection_string
  container_name    = "deadletter"
  https_only        = true

  start  = "2026-01-01"
  expiry = "2027-01-01"

  permissions {
    read   = true
    add    = true
    create = true
    write  = true
    delete = false
    list   = false
  }
}

# 5 · The endpoint. This is the module.
module "dt_endpoint_eventhub" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-digital-twins-endpoint-eventhub.git?ref=v1.0.0"

  name             = "eventhub-out"
  digital_twins_id = module.dt.id

  eventhub_primary_connection_string   = module.eh_send_rule.primary_connection_string
  eventhub_secondary_connection_string = module.eh_send_rule.secondary_connection_string

  # NOTE: no "?" before the SAS -- the sas attribute already begins with it.
  dead_letter_storage_secret = "https://${module.st_dl.name}.blob.core.windows.net/deadletter${data.azurerm_storage_account_blob_container_sas.dl.sas}"
}

output "twins_routing" {
  value = {
    endpoint_name = module.dt_endpoint_eventhub.name
    dead_lettered = module.dt_endpoint_eventhub.dead_lettering_enabled
  }
}
```

> ⚠️ The composition stops one step short of working: an **event route** in the twin graph must name `eventhub-out` before anything flows. Routes are data-plane objects with no Terraform resource — see example 10.

> 🔒 What the composition gets right: the credential is send-only on one hub, the namespace denies everything except trusted services, the SAS token can write into one container with no delete or list, and dead-lettering is on so a delivery failure leaves evidence.
</details>

## 📥 Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `name` | `string` | — | **Required.** Force-new. An event route refers to this. |
| `digital_twins_id` | `string` | — | **Required.** Force-new. |
| `eventhub_primary_connection_string` | `string` | — | **Required.** 🔒 Sensitive. From a Send-only rule. |
| `eventhub_secondary_connection_string` | `string` | — | **Required.** 🔒 Sensitive. Pass the genuine secondary. |
| `dead_letter_storage_secret` | `string` | `null` | 🔒 Sensitive. Strongly recommended. Validated for a SAS query string. |
| `timeouts` | `object(...)` | `null` | `create` / `read` / `update` / `delete`. |

<details><summary><strong>Full schemas</strong></summary>

```hcl
variable "name" {
  type = string
  # ⚠️ Force-new. An event route in the twin graph refers to the endpoint by this name.
}

variable "digital_twins_id" {
  type = string
  # ⚠️ Force-new. The endpoint nests beneath the instance, which is where write permission is needed.
}

variable "eventhub_primary_connection_string" {
  type      = string
  sensitive = true
  # 🔒 From an event-hub-scoped rule with send = true and nothing else. "Minimum of send" is a floor
  #    that RootManageSharedAccessKey also clears while being able to delete the namespace's entities.
  # Updatable in place, so key rotation is not a replacement.
}

variable "eventhub_secondary_connection_string" {
  type      = string
  sensitive = true
  # ⚠️ Pass the GENUINE secondary. Passing the primary twice is accepted and breaks rotation.
}

variable "dead_letter_storage_secret" {
  type      = string
  sensitive = true
  default   = null
  # ⚠️ Without it, an undeliverable event is dropped with no record.
  # Validated: must be an https:// URL containing "?" — no SAS token means dead-lettering does nothing.
}

variable "timeouts" {
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}
```
</details>

## 🧾 Outputs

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

> 🔒 No credentials are emitted. The connection strings and the dead-letter URL belong to the authorization rule and the storage account rather than to this endpoint, and re-emitting them would widen their reach for a caller who already holds them.

## 🧠 Architecture Notes

- **The credential is unavoidable; its blast radius is not.** The service supports identity-based Event Hubs endpoints and the pinned provider does not expose the option, so this module cannot drop the connection strings. What it can do is insist, in every place a reader will look, that they come from a Send-only rule on one event hub. That is the whole design.

- **"Minimum of `send`" is a floor and reads like guidance.** The provider's own wording is satisfied by `RootManageSharedAccessKey`, which can delete every event hub in the namespace. The variable descriptions name the correct source rather than restating the floor, because a floor that the worst option clears is not useful advice.

- **The permissions this module cannot validate are the ones that matter most.** A connection string is opaque: nothing in the value reveals whether it carries `manage`. Nor can a reviewer read the flags off an output — `terraform-azurerm-eventhub-authorization-rule` emits its keys and connection strings but not its `listen` / `send` / `manage` settings. So the reviewable surface is the rule's own module call, and that is where to look.

- **Identity-based drift is a one-way door in the wrong direction.** If someone switches the endpoint to identity-based authentication out of band, this configuration proposes setting the connection strings back, and applying reverts the improvement. Manage such an endpoint outside Terraform until the provider catches up.

- **A namespace firewall is the quiet failure mode.** With `default_action = "Deny"` and the trusted-services bypass off, the endpoint is created cleanly and delivers nothing. There is no diff and no error — the resource is genuinely fine, and the traffic is dropped upstream of it.

- **`dead_lettering_enabled` needs `nonsensitive()`, and that is safe.** Sensitivity is contagious in Terraform: a boolean derived from a sensitive value is itself treated as sensitive and cannot be a root output unmarked. It reveals whether a secret was supplied, never any of its content.

- **The name is the seam between Terraform and the data plane.** Terraform owns the endpoint; event routes own the traffic, are created outside Terraform, and reference the endpoint by name. Nothing in a plan can tell you which routes a rename or a destroy will break.

- **No `tags`.** The resource type does not support them, so the universal tail carries only `timeouts`. Tag the instance and the namespace instead.

## 🧱 Design Principles

| Concern | Secure default (empty call) | Opt-out (caller must type it) |
|---|---|---|
| Credential scope | documented and directed: a Send-only rule on one event hub | pass a wider rule, knowingly |
| Credentials in plan output | redacted — sensitive at the variable level, and on this resource the provider agrees | — |
| Credentials in outputs | never emitted; the connection strings are not re-emitted | — |
| Credentials in state | disclosed as unavoidable rather than implied to be handled | — |
| Dead-letter destination | absent but flagged: `dead_lettering_enabled` makes the gap visible in review | leave it unset, knowingly |
| Dead-letter URL shape | validated for a SAS query string, because a tokenless URL fails silently | — |
| Least privilege | the caller's write permission is scoped to the instance, not the namespace; `listKeys` is read-only | — |
| Network posture | the namespace's deny-by-default plus a trusted-services bypass is documented as the correct shape | open the namespace, knowingly |

- Before applying: confirm the rule behind the connection strings has `send` only — read its module call, since those flags are not emitted as outputs.
- Before applying: confirm the secondary string is the genuine secondary, not a second copy of the primary.
- Before applying: confirm a dead-letter destination is configured, and that its SAS token has a tracked expiry.
- Before destroying or renaming: confirm which event routes name this endpoint. Terraform cannot tell you.

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the source to a tag — `?ref=v1.0.0` — never a branch.
- Plan-only from here. A human applies from CI.
- ⚠️ Treat the state backend as holding a live Event Hubs connection string. Restrict access to it accordingly.
- ⚠️ Rotate one key at a time, applying between rotations, so delivery is never without a valid credential.
- ⚠️ Do not apply a diff that reverts an identity-based endpoint to connection strings (example 11).
- ⚠️ Before a plan that destroys or replaces this endpoint, check the twin graph's routes — they are not in state.

## 🧪 Testing

`terraform validate` and `terraform fmt -check` are the offline gate. They confirm:

- `name`, `digital_twins_id` and both connection strings are present and typed `string`;
- `dead_letter_storage_secret`, where supplied, is an HTTPS URL containing a SAS query string;
- the `timeouts` value is an object of Go duration strings - but note that a key the type does not declare is SILENTLY DISCARDED rather than refused, so a misspelling here produces no error anywhere and the provider default quietly applies;
- the module declares no `provider` block.

What only `plan` and `apply` exercise:

- whether the connection strings are correct and current;
- whether the Digital Twins instance exists and the caller can write endpoints to it;
- whether the SAS token in the dead-letter URL is valid and unexpired.

What **no** Terraform command checks at any stage, and which therefore belong in review:

- whether the rule behind the connection strings carries `send` only — the value is opaque;
- whether the secondary string is genuinely the secondary;
- whether the namespace firewall admits Digital Twins — the endpoint is created cleanly either way;
- whether any **event route** points at this endpoint. An endpoint with no route is a working resource carrying no traffic.

## 💬 Example Output

```text
Outputs:

dead_lettering_enabled = true
digital_twins_id       = "/subscriptions/00000000-.../providers/Microsoft.DigitalTwins/digitalTwinsInstances/adt-twins-prod"
id                     = "/subscriptions/00000000-.../digitalTwinsInstances/adt-twins-prod/endpoints/eventhub-out"
name                   = "eventhub-out"
```

> 💡 `dead_lettering_enabled = true` is the line to check in review, and `name` is the string an event route must match.

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Apply fails authenticating to the event hub | A connection string is stale, or belongs to a different hub. | Re-read both from the same rule. |
| Apply is accepted but no events arrive | The namespace firewall denies Digital Twins. | Enable the trusted-services bypass (example 8). |
| Still nothing arrives, and the firewall is open | No event route in the twin graph names this endpoint. | Create the route (example 10). Terraform models no route resource. |
| Plan rejects `dead_letter_storage_secret` | The URL has no `?`, so it carries no SAS token. | Append a SAS token (example 5). |
| Dead-lettering silently stopped working | The SAS token expired. The endpoint keeps reporting healthy. | Reissue the token; track its expiry as a scheduled task. |
| Events stopped after a key rotation | Both keys were regenerated before the apply. | Apply the new primary, then rotate the secondary. |
| A single rotation broke delivery | The primary string was passed as both primary and secondary. | Pass the genuine secondary (example 7). |
| Plan wants to set connection strings that are already gone | The endpoint was switched to identity-based authentication out of band. | Do not apply. Manage that endpoint outside Terraform (example 11). |
| Routes stopped delivering after a rename | `name` is force-new; the endpoint was replaced under the old routes. | Update the routes, or keep the name fixed. |
| Apply fails with an authorization error on the instance | The caller lacks `endpoints/write` on the Digital Twins instance. | Grant Azure Digital Twins Data Owner, or Contributor on the instance. |
| A leaked key turned out to be able to delete hubs | A namespace-scoped `manage` rule was used. | Re-scope to a Send-only rule on one hub (example 2), then revoke. |

## 🔗 Related Docs

- [`azurerm_digital_twins_endpoint_eventhub`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/digital_twins_endpoint_eventhub) — provider documentation for this resource.
- [`azurerm_digital_twins_instance`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/digital_twins_instance) — the instance this endpoint belongs to.
- [`azurerm_eventhub_authorization_rule`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/eventhub_authorization_rule) — the Send-only rule behind the connection strings.
- [Azure Digital Twins endpoints and event routes](https://learn.microsoft.com/azure/digital-twins/concepts-route-events) — how routes select an endpoint.
- [Managed identity for Digital Twins endpoints](https://learn.microsoft.com/azure/digital-twins/concepts-security#managed-identity-for-accessing-other-resources) — what the service supports, including the firewall bypass requirement.
- Sibling modules in this family: `terraform-azurerm-digital-twins-instance`, `terraform-azurerm-digital-twins-endpoint-eventgrid`, `terraform-azurerm-digital-twins-endpoint-servicebus`, `terraform-azurerm-digital-twins-time-series-database-connection`.
- This module's [`SCOPE.md`](./SCOPE.md).

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
