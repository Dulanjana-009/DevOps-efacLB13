terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  backend "local" {
    path = "/home/user/.local/state/libraryms-azure/terraform/terraform.tfstate"
  }
}

provider "azurerm" {
  features {}

  resource_provider_registrations = "none"
}

# ========================================
# Variables
# ========================================

variable "location" {
  type    = string
  default = "malaysiawest"
}

variable "vm_size" {
  type    = string
  default = "Standard_B2als_v2"
}

variable "ssh_source_cidr" {
  type        = string
  description = "Trusted public IPv4 address with /32"

  validation {
    condition = (
      can(cidrnetmask(var.ssh_source_cidr)) &&
      endswith(var.ssh_source_cidr, "/32")
    )
    error_message = "Provide a single IPv4 address with /32."
  }
}

# ========================================
# 1. Resource Group
# ========================================

resource "azurerm_resource_group" "library_rg" {
  name     = "libraryms-rg"
  location = var.location

  tags = {
    Project     = "Library Management System"
    Environment = "Cloud-CD"
  }
}

# ========================================
# 2. Virtual Network
# ========================================

resource "azurerm_virtual_network" "library_vnet" {
  name                = "libraryms-vnet"
  address_space       = ["10.20.0.0/16"]
  location            = azurerm_resource_group.library_rg.location
  resource_group_name = azurerm_resource_group.library_rg.name
}

# ========================================
# 3. Subnet
# ========================================

resource "azurerm_subnet" "library_subnet" {
  name                 = "libraryms-subnet"
  resource_group_name  = azurerm_resource_group.library_rg.name
  virtual_network_name = azurerm_virtual_network.library_vnet.name
  address_prefixes     = ["10.20.1.0/24"]
}

# ========================================
# 4. Public IP Address
# ========================================

resource "azurerm_public_ip" "library_ip" {
  name                = "libraryms-public-ip"
  location            = azurerm_resource_group.library_rg.location
  resource_group_name = azurerm_resource_group.library_rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "libraryms-efaclb13"
}

# ========================================
# 5. Network Security Group
# ========================================

resource "azurerm_network_security_group" "library_nsg" {
  name                = "libraryms-nsg"
  location            = azurerm_resource_group.library_rg.location
  resource_group_name = azurerm_resource_group.library_rg.name

  security_rule {
    name                       = "Allow-Trusted-SSH"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.ssh_source_cidr
    destination_address_prefix = "*"
  }
  security_rule {
    name                       = "Allow-Public-HTTP"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-Public-HTTPS"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
}

# ========================================
# 6. Network Interface
# ========================================

resource "azurerm_network_interface" "library_nic" {
  name                = "libraryms-nic"
  location            = azurerm_resource_group.library_rg.location
  resource_group_name = azurerm_resource_group.library_rg.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.library_subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.library_ip.id
  }
}

# ========================================
# 7. Associate NSG with NIC
# ========================================

resource "azurerm_network_interface_security_group_association" "library_nsg_assoc" {
  network_interface_id      = azurerm_network_interface.library_nic.id
  network_security_group_id = azurerm_network_security_group.library_nsg.id
}

# ========================================
# 8. Ubuntu Virtual Machine
# ========================================

resource "azurerm_linux_virtual_machine" "library_vm" {
  name                = "libraryms-vm"
  resource_group_name = azurerm_resource_group.library_rg.name
  location            = azurerm_resource_group.library_rg.location
  size                = var.vm_size

  admin_username                  = "azureuser"
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.library_nic.id
  ]

  admin_ssh_key {
    username   = "azureuser"
    public_key = file(pathexpand("~/.ssh/libraryms_azure.pub"))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 32
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  depends_on = [
    azurerm_network_interface_security_group_association.library_nsg_assoc
  ]

  tags = {
    Project     = "Library Management System"
    Environment = "Cloud-CD"
  }
}

# ========================================
# 9. Secure Persistent MongoDB Data Disk
# ========================================

resource "azurerm_managed_disk" "mongo_data" {
  name                 = "libraryms-mongo-disk"
  location             = azurerm_resource_group.library_rg.location
  resource_group_name  = azurerm_resource_group.library_rg.name
  storage_account_type = "StandardSSD_LRS"
  create_option        = "Empty"
  disk_size_gb         = 16

  network_access_policy         = "DenyAll"
  public_network_access_enabled = false

  lifecycle {
    prevent_destroy = true
  }
}

# ========================================
# 10. Attach MongoDB Data Disk
# ========================================

resource "azurerm_virtual_machine_data_disk_attachment" "mongo_attachment" {
  managed_disk_id    = azurerm_managed_disk.mongo_data.id
  virtual_machine_id = azurerm_linux_virtual_machine.library_vm.id
  lun                = 0
  caching            = "None"
}

# ========================================
# Terraform Outputs
# ========================================

output "resource_group" {
  value = azurerm_resource_group.library_rg.name
}

output "vm_name" {
  value = azurerm_linux_virtual_machine.library_vm.name
}

output "public_ip_address" {
  value = azurerm_public_ip.library_ip.ip_address
}

output "ssh_username" {
  value = azurerm_linux_virtual_machine.library_vm.admin_username
}
