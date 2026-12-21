# The existing launcher also trusts the GCP host through Google federation.
data "azuread_service_principal" "foofrix_launcher" {
  client_id = "00be912d-22ec-41d9-99a9-d396b7bfed0d"
}

resource "azurerm_role_definition" "launcher" {
  name  = "FooFrix Worker Power Operator"
  scope = "/subscriptions/${azurerm_subscription.foofrix.subscription_id}"

  permissions {
    actions = [
      "Microsoft.Compute/virtualMachines/read",
      "Microsoft.Compute/virtualMachines/instanceView/read",
      "Microsoft.Compute/virtualMachines/start/action",
      "Microsoft.Compute/virtualMachines/deallocate/action",
    ]
  }
}

resource "azurerm_role_assignment" "launcher" {
  scope              = azurerm_role_definition.launcher.scope
  role_definition_id = azurerm_role_definition.launcher.role_definition_resource_id
  principal_id       = data.azuread_service_principal.foofrix_launcher.object_id
}
