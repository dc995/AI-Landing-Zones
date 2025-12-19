variable "enable_telemetry" {
  type        = bool
  default     = true
  description = <<DESCRIPTION
This variable controls whether or not telemetry is enabled for the module.
For more information see <https://aka.ms/avm/telemetryinfo>.
If it is set to false, then no telemetry will be collected.
DESCRIPTION
}

variable "resource_group_name" {
  type        = string
  default     = "ai-lz-rg-01"
  description = "Name of the resource group that will host the sandbox deployment."
}

variable "location" {
  type        = string
  default     = "eastus2"
  description = "Azure region for the sandbox deployment (matches the azd environment location)."

  validation {
    condition = contains([
      "centralus",
      "eastus",
      "eastus2",
      "northcentralus",
      "southcentralus",
      "westcentralus",
      "westus",
      "westus2"
    ], lower(var.location))
    error_message = "The sandbox deployment supports US regions only. Select one of: centralus, eastus, eastus2, northcentralus, southcentralus, westcentralus, westus, westus2."
  }
}

variable "vnet_name" {
  type        = string
  default     = "ai-lz-vnet-01"
  description = "Name of the virtual network created for the sandbox deployment."
}

variable "vnet_address_space" {
  type        = string
  default     = "192.168.0.0/23"
  description = "CIDR block assigned to the sandbox virtual network."
}

variable "key_vault_additional_ip_rules" {
  type        = list(string)
  default     = []
  description = "Additional IPv4 CIDR blocks (e.g. runner /32 addresses) that should be temporarily allowed to write secrets to the sandbox Key Vault."
}

variable "enable_customer_managed_keys" {
  type        = bool
  default     = false
  description = "Enable customer-managed keys (CMK) for supported services (Cosmos DB, Storage) and enable CMK enforcement policy for Azure AI Search."
}

variable "customer_managed_key_name" {
  type        = string
  default     = "cmk"
  description = "Key Vault key name to create and use when enable_customer_managed_keys is true."
}