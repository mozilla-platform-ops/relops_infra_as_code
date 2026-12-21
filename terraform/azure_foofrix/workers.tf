resource "azurerm_resource_group" "workers" {
  name     = "rg-foofrix-workers"
  location = "westus3"
  tags     = local.common_tags
}

# Keep the network outside the launcher's disposable compute group.
resource "azurerm_virtual_network" "workers" {
  name                = "vnet-foofrix-workers"
  resource_group_name = azurerm_resource_group.foofrix.name
  location            = azurerm_resource_group.workers.location
  address_space       = ["10.43.0.0/24"]
  tags                = local.common_tags

  depends_on = [azurerm_resource_provider_registration.this["Microsoft.Network"]]
}

resource "azurerm_subnet" "workers" {
  name                            = "workers"
  resource_group_name             = azurerm_virtual_network.workers.resource_group_name
  virtual_network_name            = azurerm_virtual_network.workers.name
  address_prefixes                = azurerm_virtual_network.workers.address_space
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "workers" {
  name                = "nsg-foofrix-workers"
  resource_group_name = azurerm_virtual_network.workers.resource_group_name
  location            = azurerm_virtual_network.workers.location
  tags                = local.common_tags

  security_rule {
    name                       = "deny-inbound"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "workers" {
  subnet_id                 = azurerm_subnet.workers.id
  network_security_group_id = azurerm_network_security_group.workers.id
}

resource "azurerm_public_ip" "egress" {
  name                = "pip-foofrix-workers-egress"
  resource_group_name = azurerm_virtual_network.workers.resource_group_name
  location            = azurerm_virtual_network.workers.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

resource "azurerm_nat_gateway" "workers" {
  name                = "nat-foofrix-workers"
  resource_group_name = azurerm_virtual_network.workers.resource_group_name
  location            = azurerm_virtual_network.workers.location
  sku_name            = "Standard"
  tags                = local.common_tags
}

resource "azurerm_nat_gateway_public_ip_association" "workers" {
  nat_gateway_id       = azurerm_nat_gateway.workers.id
  public_ip_address_id = azurerm_public_ip.egress.id
}

resource "azurerm_subnet_nat_gateway_association" "workers" {
  subnet_id      = azurerm_subnet.workers.id
  nat_gateway_id = azurerm_nat_gateway.workers.id
}
