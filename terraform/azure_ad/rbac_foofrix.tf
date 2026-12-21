# The existing launcher also trusts the GCP host through Google federation.
data "azuread_service_principal" "foofrix_launcher" {
  client_id = "00be912d-22ec-41d9-99a9-d396b7bfed0d"
}

locals {
  # RELOPS-2743. Apply azure_foofrix first to create these scopes.
  launcher_subscription = "/subscriptions/${var.foofrix_subscription_id}"
  foofrix_rg            = "${local.launcher_subscription}/resourceGroups/rg-foofrix"
  launcher_power_actions = [
    "Microsoft.Compute/virtualMachines/read",
    "Microsoft.Compute/virtualMachines/instanceView/read",
    "Microsoft.Compute/virtualMachines/start/action",
    "Microsoft.Compute/virtualMachines/deallocate/action",
  ]
  launcher_roles = {
    power = {
      name    = "FooFrix Worker Power Operator"
      actions = local.launcher_power_actions
    }
    capacity = {
      name = "FooFrix Compute Capacity Reader"
      actions = [
        "Microsoft.Compute/locations/usages/read",
        "Microsoft.Compute/skus/read",
        "Microsoft.Compute/locations/operations/read",
      ]
    }
    join = {
      name = "FooFrix Worker Network Join"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/read",
        "Microsoft.Network/virtualNetworks/subnets/join/action",
        "Microsoft.Network/networkSecurityGroups/read",
        "Microsoft.Network/networkSecurityGroups/join/action",
      ]
    }
    provision = {
      name = "FooFrix Worker Provisioner"
      actions = concat(local.launcher_power_actions, [
        "Microsoft.Resources/subscriptions/resourceGroups/read",
        "Microsoft.Resources/deployments/read",
        "Microsoft.Resources/deployments/write",
        "Microsoft.Resources/deployments/validate/action",
        "Microsoft.Resources/deployments/operations/read",
        "Microsoft.Resources/deployments/operationStatuses/read",
        "Microsoft.Compute/virtualMachines/write",
        "Microsoft.Compute/virtualMachines/delete",
        "Microsoft.Compute/virtualMachines/runCommand/action",
        "Microsoft.Compute/virtualMachines/runCommands/read",
        "Microsoft.Compute/virtualMachines/runCommands/write",
        "Microsoft.Compute/virtualMachines/runCommands/delete",
        "Microsoft.Compute/virtualMachines/extensions/read",
        "Microsoft.Compute/virtualMachines/extensions/write",
        "Microsoft.Compute/virtualMachines/extensions/delete",
        "Microsoft.Compute/disks/read",
        "Microsoft.Compute/disks/write",
        "Microsoft.Compute/disks/delete",
        "Microsoft.Network/networkInterfaces/read",
        "Microsoft.Network/networkInterfaces/write",
        "Microsoft.Network/networkInterfaces/delete",
        "Microsoft.Network/networkInterfaces/join/action",
      ])
    }
  }
}

resource "azurerm_role_definition" "launcher" {
  for_each = local.launcher_roles
  name     = each.value.name
  scope    = local.launcher_subscription

  permissions {
    actions = each.value.actions
  }
}

resource "azurerm_role_assignment" "launcher" {
  for_each = {
    capacity  = { role = "capacity", scope = local.launcher_subscription }
    provision = { role = "provision", scope = "${local.foofrix_rg}-workers" }
    subnet    = { role = "join", scope = "${local.foofrix_rg}/providers/Microsoft.Network/virtualNetworks/vnet-foofrix-workers/subnets/workers" }
    nsg       = { role = "join", scope = "${local.foofrix_rg}/providers/Microsoft.Network/networkSecurityGroups/nsg-foofrix-workers" }
    t4_1      = { role = "power", scope = "${local.foofrix_rg}/providers/Microsoft.Compute/virtualMachines/foofrix-win-t4-1" }
    t4_2      = { role = "power", scope = "${local.foofrix_rg}/providers/Microsoft.Compute/virtualMachines/foofrix-win-t4-2" }
  }

  scope              = each.value.scope
  role_definition_id = azurerm_role_definition.launcher[each.value.role].role_definition_resource_id
  principal_id       = data.azuread_service_principal.foofrix_launcher.object_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "launcher_gallery" {
  for_each = {
    windows_24h2 = "${local.foofrix_rg}/providers/Microsoft.Compute/galleries/foofrix"
    windows_25h2 = "${local.foofrix_rg}/providers/Microsoft.Compute/galleries/win11_64_25h2"
  }
  scope                = each.value
  role_definition_name = "Reader"
  principal_id         = data.azuread_service_principal.foofrix_launcher.object_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "launcher_identity" {
  scope                = "${local.foofrix_rg}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-foofrix-worker"
  role_definition_name = "Managed Identity Operator"
  principal_id         = data.azuread_service_principal.foofrix_launcher.object_id
  principal_type       = "ServicePrincipal"
}
