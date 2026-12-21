mock_provider "azuread" {}
mock_provider "azurerm" {}
mock_provider "aws" {}

run "launcher_access" {
  command = plan
  plan_options {
    target = [azurerm_role_assignment.launcher, azurerm_role_assignment.launcher_gallery, azurerm_role_assignment.launcher_identity]
  }

  assert {
    condition = (
      data.azuread_service_principal.foofrix_launcher.client_id == "00be912d-22ec-41d9-99a9-d396b7bfed0d" &&
      azurerm_role_assignment.launcher["provision"].scope == "${local.foofrix_rg}-workers" &&
      azurerm_role_assignment.launcher["capacity"].scope == "/subscriptions/aad679e2-a117-47c8-9deb-d0fd494032d9" &&
      alltrue([for action in local.launcher_roles.capacity.actions : endswith(action, "/read")]) &&
      length(azurerm_role_assignment.launcher) == 6 &&
      alltrue([for n in [1, 2] : endswith(azurerm_role_assignment.launcher["t4_${n}"].scope, "/virtualMachines/foofrix-win-t4-${n}")]) &&
      toset(one(azurerm_role_definition.launcher["power"].permissions).actions) == toset([
        "Microsoft.Compute/virtualMachines/read",
        "Microsoft.Compute/virtualMachines/instanceView/read",
        "Microsoft.Compute/virtualMachines/start/action",
        "Microsoft.Compute/virtualMachines/deallocate/action",
      ])
    )
    error_message = "Provision only in the worker group and limit shared VM access to power operations."
  }

  assert {
    condition = (
      azurerm_role_assignment.launcher["subnet"].scope == "${local.foofrix_rg}/providers/Microsoft.Network/virtualNetworks/vnet-foofrix-workers/subnets/workers" &&
      azurerm_role_assignment.launcher["nsg"].scope == "${local.foofrix_rg}/providers/Microsoft.Network/networkSecurityGroups/nsg-foofrix-workers" &&
      azurerm_role_assignment.launcher_identity.scope == "${local.foofrix_rg}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-foofrix-worker" &&
      azurerm_role_assignment.launcher_identity.role_definition_name == "Managed Identity Operator" &&
      alltrue([for grant in azurerm_role_assignment.launcher_gallery : grant.role_definition_name == "Reader"])
    )
    error_message = "Restrict launcher network, identity and gallery access to FooFrix."
  }
}
