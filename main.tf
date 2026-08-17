resource "azurerm_resource_group" "rgblock" {
  name     = "rg-azure-devops"
  location = "Central India"
}

resource "azurerm_virtual_network" "vnetblock" {
  name                = "vnetwa-network"
  location            = azurerm_resource_group.rgblock.location
  resource_group_name = azurerm_resource_group.rgblock.name
  address_space       = ["10.0.0.0/16"]
}

resource "azurerm_subnet" "subnetblock" {
  name                 = "example-subnet"
  resource_group_name  = azurerm_resource_group.rgblock.name
  virtual_network_name = azurerm_virtual_network.vnetblock.name
    address_prefixes     = ["10.0.1.0/24"]
}
# resource "azurerm_network_interface" "nicblock" {
#   name                = "example-nic"
#   location            = azurerm_resource_group.rgblock.location
#   resource_group_name = azurerm_resource_group.rgblock.name

#   ip_configuration {
#     name                          = "internal"
#     subnet_id                     = azurerm_subnet.subnetblock.id
#     private_ip_address_allocation = "Dynamic"
#   }
# }
resource "azurerm_network_interface" "nicblock2" {
  name                = "example-nic2"
  location            = azurerm_resource_group.rgblock.location
  resource_group_name = azurerm_resource_group.rgblock.name

  ip_configuration {
    name                          = "internal2"
    subnet_id                     = azurerm_subnet.subnetblock.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id = azurerm_public_ip.pipblock.id
  }
}

# resource "azurerm_linux_virtual_machine" "vmblock" {
#   name                = "VmNew-machine"
#   resource_group_name = azurerm_resource_group.rgblock.name
#   location            = azurerm_resource_group.rgblock.location
#   size                = "Standard_D4_v5"
#   admin_username      = "adminuser"
#   admin_password = "password@123"
#   disable_password_authentication = false
#   network_interface_ids = [
#     azurerm_network_interface.nicblock.id,
#   ]

#   os_disk {
#     caching              = "ReadWrite"
#     storage_account_type = "Standard_LRS"
#   }

#   source_image_reference {
#     publisher = "Canonical"
#     offer     = "0001-com-ubuntu-server-jammy"
#     sku       = "22_04-lts"
#     version   = "latest"
#   }
# }
resource "azurerm_linux_virtual_machine" "vmblock2" {
  name                = "VmNew-machine2"
  resource_group_name = azurerm_resource_group.rgblock.name
  location            = azurerm_resource_group.rgblock.location
  size                = "Standard_D4_v5"
  admin_username      = "adminuser1"
  admin_password = "password@1234"
  disable_password_authentication = false
  network_interface_ids = [
    azurerm_network_interface.nicblock2.id,
  ]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts"
    version   = "latest"
  }
}
resource "azurerm_public_ip" "pipblock" {
  name                = "pip1"
  resource_group_name = azurerm_resource_group.rgblock.name
  location            = azurerm_resource_group.rgblock.location
  allocation_method   = "Static"

  tags = {
    environment = "Production"
  }
}
resource "azurerm_network_security_group" "nsgblock" {
  name                = "nsg1"
  location            = azurerm_resource_group.rgblock.location
  resource_group_name = azurerm_resource_group.rgblock.name

  security_rule {
    name                       = "test123"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = {
    environment = "Production"
  }

}
resource "azurerm_subnet_network_security_group_association" "associationblock" {
  subnet_id                 = azurerm_subnet.subnetblock.id
  network_security_group_id = azurerm_network_security_group.nsgblock.id
}