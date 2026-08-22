# ---------------------------------------------------------------------------------------------------------------------
# Primary identity
#
# An Azure Digital Twins endpoint routes events out of the twin graph. This one targets an Event Hub.
#
# READ FIRST -- THIS ENDPOINT IS KEY-BASED, AND HERE THAT *IS* A PROVIDER LIMITATION.
# Azure Digital Twins supports identity-based authentication to Event Hubs endpoints at the service level, but the
# pinned provider pins the request to key-based: the create/update payload sets the endpoint's authentication type to
# KeyBased unconditionally, and no identity or authentication-type argument exists on this resource. So a key-based
# endpoint is what Terraform can express today.
#
# What follows from that: the least-privilege lever available is the SCOPE of the rule behind the connection strings.
# The service needs only `send`. Use a Send-only authorization rule on the specific event hub, never the namespace's
# RootManageSharedAccessKey -- which can delete every entity in the namespace.
#
# READ SECOND -- THE CONNECTION STRINGS LIVE IN TERRAFORM STATE IN PLAINTEXT.
# `sensitive = true` redacts plan and apply output. It does NOT encrypt state. Both connection strings, and the
# dead-letter SAS URL, are written to the state file as they were supplied. "This module emits no secrets" and
# "secrets stay out of state" are different claims, and only the first is true here. The control that matters is an
# encrypted, access-controlled remote backend -- never a local state file in a repository.
# ---------------------------------------------------------------------------------------------------------------------

variable "name" {
  description = <<-EOT
    The name of the Digital Twins Event Hub endpoint. This is the endpoint name event routes refer to, so it appears in
    the twin graph's routing configuration rather than only in Azure. It is also the first path segment under the
    dead-letter container: undelivered events land at
    "<container>/<endpoint-name>/<year>/<month>/<day>/<hour>/<event-id>.json", so renaming the endpoint starts a new
    prefix and leaves the old one behind.

    Immutable: changing it forces a new endpoint to be created. A route pointing at the old name stops delivering
    until it is updated, so treat the name as fixed once routes exist.

    Shape, and one oddity worth knowing: the provider validates this endpoint name with the *Digital Twins instance*
    name validator, not an endpoint-specific one. The effective rules are therefore the instance's -- 3 to 63
    characters, beginning and ending with a letter or a number, and containing only letters, numbers and hyphens. No
    underscores, no periods, no leading or trailing hyphen. Both halves are enforced below so the failure arrives
    against this variable rather than as a provider-level message about an instance name.

    The name is not globally unique -- it only has to be unique among the endpoints of one instance -- and Azure does
    not reserve it. Nothing in Terraform can tell you which routes name it; see the note on the `timeouts` variable
    about deletion.
  EOT
  type        = string

  validation {
    condition     = length(var.name) >= 3 && length(var.name) <= 63
    error_message = "name must be 3 to 63 characters long. The provider applies the Digital Twins instance name validator to this endpoint name, which is where that length range comes from."
  }

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9-]+[A-Za-z0-9]$", var.name))
    error_message = "name must begin and end with a letter or a number and contain only letters, numbers and hyphens. Underscores and periods are rejected, as is a leading or trailing hyphen. This mirrors the validator the provider actually applies to this field."
  }
}

variable "digital_twins_id" {
  description = <<-EOT
    The Resource ID of the Digital Twins instance this endpoint belongs to. Wire this from
    `terraform-azurerm-digital-twins-instance`'s `id` output.

    The endpoint is a child resource of the instance, so its own Resource ID nests beneath it -- which is also where the
    caller needs write permission, rather than on the Event Hubs namespace. The subscription comes from the caller's
    provider configuration; the resource group and the instance name come from this ID, which is why the endpoint can
    only ever be created in the instance's own resource group.

    Immutable: changing it forces a new endpoint to be created.

    Two shape checks are enforced below, because both mistakes are common and neither produces a helpful message
    otherwise:

      1. It must be an INSTANCE id and nothing deeper. An endpoint id extends the same path with "/endpoints/<name>",
         and a bare namespace or Event Hubs id will not parse at all. The check is anchored at both ends for exactly
         this reason.
      2. Casing matters. The provider parses this ID case-sensitively on its fixed segments, so
         "/resourcegroups/" or "Microsoft.Digitaltwins" is rejected even though Azure itself treats resource IDs as
         case-insensitive. An ID copied out of a portal URL or hand-typed is the usual source. Take it from the
         sibling module's output and the question does not arise.
  EOT
  type        = string

  validation {
    condition     = can(regex("^/subscriptions/[^/]+/resourcegroups/[^/]+/providers/microsoft[.]digitaltwins/digitaltwinsinstances/[^/]+$", lower(var.digital_twins_id)))
    error_message = "digital_twins_id must be a Digital Twins INSTANCE Resource ID of the form /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.DigitalTwins/digitalTwinsInstances/<name>. An endpoint ID (the same path plus /endpoints/<name>), an Event Hubs namespace ID, or a bare instance name will all be rejected here rather than failing later inside the provider."
  }

  validation {
    condition     = !can(regex("^/subscriptions/[^/]+/resourcegroups/[^/]+/providers/microsoft[.]digitaltwins/digitaltwinsinstances/[^/]+$", lower(var.digital_twins_id))) || can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]DigitalTwins/digitalTwinsInstances/[^/]+$", var.digital_twins_id))
    error_message = "digital_twins_id has the right shape but the wrong casing. The provider parses this ID case-sensitively on its fixed segments: they must read exactly \"resourceGroups\", \"Microsoft.DigitalTwins\" and \"digitalTwinsInstances\". Prefer wiring the sibling instance module's id output over copying an ID out of a portal URL."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# Credentials -- required by the provider; the lever you do control is how narrowly the rule behind them is scoped
#
# Blast radius, stated plainly, because no Azure role limits it: a Shared Access Signature connection string is a
# bearer credential evaluated by the Event Hubs data plane. Whoever holds it has the rights of the rule that issued it,
# from anywhere, until that rule's key is regenerated. Azure RBAC does not constrain it and cannot revoke it. A
# Send-only rule on one event hub means a leaked string can publish events to that one hub; a namespace rule carrying
# `manage` means it can delete every event hub in the namespace.
# ---------------------------------------------------------------------------------------------------------------------

variable "eventhub_primary_connection_string" {
  description = <<-EOT
    The primary connection string of an Event Hub authorization rule. The service requires a minimum of `send`
    permission -- and send is all it should have. Required by the provider; there is no way to omit it and no
    identity-based alternative on this resource.

    A live credential. Provision it out of band and pass a reference; do not commit it. It is written to Terraform
    state in plaintext -- `sensitive = true` redacts output, it does not encrypt state.

    Where to get it, and how to scope it. Wire this from `terraform-azurerm-eventhub-authorization-rule`'s
    `primary_connection_string` output, created with `send = true` and both `listen` and `manage` left false. That rule
    is scoped to one event hub, so a leaked key reaches that event hub only.

    Do not pass the namespace's `RootManageSharedAccessKey` connection string. It satisfies the "minimum send"
    requirement and grants far more: it can delete every event hub in the namespace. That specific case IS detectable
    in the value -- the rule's name is part of the connection string -- and it is rejected below.

    Entity scope, which is the part people miss. A key-based endpoint has no separate field naming the target event
    hub; the ID contains the instance, and the entity is identified only by the connection string. An authorization
    rule created ON an event hub yields a connection string carrying an "EntityPath=<hub>" component; a namespace-level
    rule's connection string does not. A namespace-level string is therefore both wider than necessary and missing the
    entity. This is reported as an output rather than rejected, because a connection string can legitimately be
    assembled by hand and the module should not refuse a value it cannot fully verify.

    Updatable in place: rotating the rule's keys is an in-place update here, not a replacement. The endpoint keeps
    delivering across the change.

    What the provider itself checks is only that the string is not empty. Everything else about it -- whether the key
    is current, whether the rule still exists, what rights it carries -- is discovered at apply time by Azure, or not
    at all.
  EOT
  type        = string
  sensitive   = true

  validation {
    condition     = length(trimspace(var.eventhub_primary_connection_string)) > 0
    error_message = "eventhub_primary_connection_string must not be empty or whitespace. The provider rejects an empty value, and an unresolved lookup that yielded \"\" is the usual cause."
  }

  validation {
    condition     = strcontains(var.eventhub_primary_connection_string, "Endpoint=sb://")
    error_message = "eventhub_primary_connection_string must be an Event Hubs connection string, which contains \"Endpoint=sb://\" -- for example Endpoint=sb://<namespace>.servicebus.windows.net/;SharedAccessKeyName=<rule>;SharedAccessKey=<key>;EntityPath=<hub>. The values most often passed here by mistake are an ARM Resource ID (starting /subscriptions/), a bare primary_key rather than primary_connection_string, or an Event Grid access key from the sibling endpoint module."
  }

  validation {
    condition     = !strcontains(var.eventhub_primary_connection_string, "RootManageSharedAccessKey")
    error_message = "eventhub_primary_connection_string is the namespace's RootManageSharedAccessKey, which carries Manage rights over the whole Event Hubs namespace. If that string has been in a variables file, a pipeline log or a state file, treat it as compromised: regenerate its keys in the namespace now, then create a Send-only authorization rule on the specific event hub and pass that rule's connection strings instead. This endpoint needs send and nothing more."
  }
}

variable "eventhub_secondary_connection_string" {
  description = <<-EOT
    The secondary connection string of the same Event Hub authorization rule. Required -- the service takes both so it
    can fail over between them without an endpoint update.

    A live credential, handled and scoped exactly as the primary above, and equally present in state in plaintext.

    Supply the genuine secondary connection string. Passing the primary twice satisfies the provider and defeats the
    point of the pair: a single rotation then breaks delivery instead of being absorbed. The module cannot reject that
    -- a validation may only reference its own variable, so no check here can see the primary -- but the pair is
    compared in an output, which is the only place the difference is visible at all: the plan redacts both values, so
    two identical strings look exactly like two different ones.
  EOT
  type        = string
  sensitive   = true

  validation {
    condition     = length(trimspace(var.eventhub_secondary_connection_string)) > 0
    error_message = "eventhub_secondary_connection_string must not be empty or whitespace. The provider requires both strings; there is no single-key form of this endpoint."
  }

  validation {
    condition     = strcontains(var.eventhub_secondary_connection_string, "Endpoint=sb://")
    error_message = "eventhub_secondary_connection_string must be an Event Hubs connection string, which contains \"Endpoint=sb://\". Read it from the same authorization rule as the primary -- its secondary_connection_string output, not its secondary_key."
  }

  validation {
    condition     = !strcontains(var.eventhub_secondary_connection_string, "RootManageSharedAccessKey")
    error_message = "eventhub_secondary_connection_string is the namespace's RootManageSharedAccessKey, which carries Manage rights over the whole Event Hubs namespace. Treat that credential as compromised and regenerate its keys, then pass the secondary connection string of a Send-only rule scoped to the specific event hub."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# Dead-lettering
# ---------------------------------------------------------------------------------------------------------------------

variable "dead_letter_storage_secret" {
  description = <<-EOT
    A blob container URL with a SAS token appended, where undeliverable events are written, in the form
    "https://<account>.blob.core.windows.net/<container>?<SASToken>". Defaults to null (no dead-lettering).

    The URL and the secret are one string. That is unusual and it is the source of most mistakes here: the container
    location is not sensitive, the SAS token is, and they arrive concatenated. The whole value is therefore treated as
    a credential -- the provider marks the field sensitive, this module marks the variable sensitive, and the value is
    in state in plaintext like any other secret.

    Strongly recommended, and deliberately not defaulted. Without it, an event the endpoint cannot deliver -- after the
    service's own retries, or once the event's time-to-live expires -- is dropped with no record. That is silent data
    loss in a telemetry pipeline. It is not defaulted because there is no storage account this module could invent;
    supplying one is a caller decision.

    Scope the SAS narrowly: Azure needs `write` on the destination container and nothing else. That is not enforced
    here, because a service SAS backed by a stored access policy carries no permissions in the URL at all and a check
    would reject it, so the shape is validated and the permission set is left to review.

    Two composition traps, both caught below:

      - The `sas` attribute of the blob-container SAS data source already begins with the "?" delimiter. Appending it
        after a literal "?" produces "??" and a URL Azure will not use. Concatenate the container URL and the sas
        value directly, with no separator of your own.
      - A storage account access key is not a SAS token. A real SAS always carries a "sig=" component; an account key
        pasted into the query position does not, and it would also hand out far more than write-to-one-container.

    Undelivered events land at "<container>/<endpoint-name>/<year>/<month>/<day>/<hour>/<event-id>.json", so a blob
    lifecycle rule can be scoped to this endpoint's own prefix. See the `dead_letter_blob_prefix` output.

    Note the SAS token expires. When it does, dead-lettering stops working while the endpoint keeps reporting healthy,
    so track its expiry alongside other credential rotations. Nothing at plan or apply time verifies that the token is
    valid, unexpired, or able to write -- Azure stores the string and only discovers the problem when it first needs to
    dead-letter something, which is precisely the moment nobody is watching.

    Removing the value later is supported and is an in-place update: the provider sends an empty dead-letter secret
    rather than omitting the field, so dead-lettering is switched off rather than left as it was.
  EOT
  type        = string
  sensitive   = true
  default     = null

  validation {
    condition     = var.dead_letter_storage_secret == null ? true : (startswith(var.dead_letter_storage_secret, "https://") && strcontains(var.dead_letter_storage_secret, "?"))
    error_message = "dead_letter_storage_secret must be an HTTPS blob container URL that includes a SAS query string, e.g. \"https://<account>.blob.core.windows.net/<container>?<SASToken>\". A container URL with no \"?\" carries no SAS token, so the service cannot write dead-lettered events and they are dropped silently."
  }

  validation {
    condition     = var.dead_letter_storage_secret == null ? true : !strcontains(var.dead_letter_storage_secret, "??")
    error_message = "dead_letter_storage_secret contains \"??\". The blob-container SAS data source emits its sas attribute with the \"?\" delimiter already prefixed, so appending it after a literal \"?\" doubles the separator and produces a URL Azure will not use. Join the container URL and the sas value with no separator of your own."
  }

  validation {
    condition     = var.dead_letter_storage_secret == null ? true : strcontains(lower(var.dead_letter_storage_secret), "sig=")
    error_message = "dead_letter_storage_secret has a query string but no \"sig=\" component, so it is not a Shared Access Signature. A storage account access key pasted after the \"?\" is the usual cause -- it is not a SAS token, and it would also grant far more than the write-to-one-container access dead-lettering needs. Generate a container SAS instead."
  }

  validation {
    condition     = var.dead_letter_storage_secret == null ? true : can(regex("^https://[^/?]+/[^/?]+", var.dead_letter_storage_secret))
    error_message = "dead_letter_storage_secret must name a CONTAINER, not just the account's blob endpoint: there must be a path segment between the host and the query string, as in \"https://<account>.blob.core.windows.net/<container>?<SASToken>\". Azure writes dead-lettered events into a container and has none to choose if one is not named."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# Universal tail -- this resource type does not support tags, so only timeouts is carried
#
# Confirmed against the schema rather than assumed: the endpoint block exposes no `tags` attribute at all. Tag the
# Digital Twins instance and the Event Hubs namespace instead; there is nothing to tag here.
# ---------------------------------------------------------------------------------------------------------------------

variable "timeouts" {
  description = <<-EOT
    Optional operation timeouts, as Go duration strings such as "30m", "45m" or "1h30m". A bare number is not a
    duration and is rejected below.

    The provider's own defaults, which apply when this is left null:
      create = 30m
      read   = 5m
      update = 30m
      delete = 30m

    All four keys are accepted because the resource supports all four. Note that object type conversion silently
    discards a key the type does not declare -- a fifth attribute here produces no error and no effect -- so check the
    spelling of any key that appears to do nothing.

    Deleting this endpoint does not delete the event hub -- only the routing configuration that points at it. Any
    event route in the twin graph still naming this endpoint stops delivering, so remove or re-point routes first.
    Terraform models no event-route resource, so nothing in the plan can tell you which routes are affected. The
    delete path consults no provider `features {}` flag and has no soft-delete or recovery behaviour: the endpoint is
    removed when the delete completes.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null

  validation {
    condition = var.timeouts == null ? true : alltrue([
      for v in [var.timeouts.create, var.timeouts.read, var.timeouts.update, var.timeouts.delete] :
      v == null || v == "0" || !can(regex("^[0-9]+([.][0-9]+)?$", v))
    ])
    error_message = "Every supplied timeouts value must carry a unit, as a Go duration string: \"30m\", \"90s\", \"1h30m\". A bare number such as \"30\" is not a duration and is rejected by the provider with a message that does not name this variable."
  }
}
