# Routes Azure Digital Twins events to an Event Hub.
#
# Azure Digital Twins supports managed-identity authentication for Event Hubs endpoints at the service level, but the
# pinned provider exposes no identity field on this resource — only the two connection strings, both required. So the
# least-privilege lever available is the SCOPE of the rule behind them: a Send-only rule on the specific event hub,
# never the namespace's RootManageSharedAccessKey.
resource "azurerm_digital_twins_endpoint_eventhub" "this" {
  # Both force-new. The endpoint name is what event routes refer to.
  name             = var.name
  digital_twins_id = var.digital_twins_id

  # Updatable in place — rotating the authorization rule's keys is not a replacement.
  eventhub_primary_connection_string   = var.eventhub_primary_connection_string
  eventhub_secondary_connection_string = var.eventhub_secondary_connection_string

  # Not defaulted: without it, an undeliverable event is dropped with no record. See variables.tf.
  dead_letter_storage_secret = var.dead_letter_storage_secret

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []
    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}
