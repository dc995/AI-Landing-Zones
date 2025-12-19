module "foundry_ptn" {
  source = "../avm-ptn-aiml-ai-foundry"

  #configure the base resource
  base_name                  = coalesce(var.name_prefix, "foundry")
  location                   = azurerm_resource_group.this.location
  resource_group_resource_id = azurerm_resource_group.this.id
  #pass through the resource definitions
  ai_foundry                          = local.foundry_ai_foundry
  ai_model_deployments                = var.ai_foundry_definition.ai_model_deployments
  ai_projects                         = var.ai_foundry_definition.ai_projects
  ai_search_definition                = local.foundry_ai_search_definition
  cosmosdb_definition                 = local.foundry_cosmosdb_definition
  create_byor                         = var.ai_foundry_definition.create_byor
  create_private_endpoints            = false
  enable_telemetry                    = var.enable_telemetry
  key_vault_definition                = local.foundry_key_vault_definition
  law_definition                      = var.ai_foundry_definition.law_definition
  private_endpoint_subnet_resource_id = module.ai_lz_vnet.subnets["PrivateEndpointSubnet"].resource_id
  storage_account_definition          = local.foundry_storage_account_definition

  depends_on = [azapi_resource_action.purge_ai_foundry]
}

locals {
}

resource "azapi_update_resource" "ai_foundry_disable_public_access" {
  type        = "Microsoft.CognitiveServices/accounts@2025-04-01-preview"
  resource_id = module.foundry_ptn.ai_foundry_id

  body = {
    properties = {
      publicNetworkAccess = "Disabled"
    }
  }

  depends_on = [module.foundry_ptn]
}

resource "time_sleep" "ai_foundry_private_endpoint_ready" {
  create_duration = var.ai_foundry_definition.private_endpoint_wait_duration

  depends_on = [azapi_update_resource.ai_foundry_disable_public_access]
}

resource "azurerm_private_endpoint" "ai_foundry" {
  location            = azurerm_resource_group.this.location
  name                = "pe-${module.foundry_ptn.ai_foundry_name}"
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = module.ai_lz_vnet.subnets["PrivateEndpointSubnet"].resource_id

  private_service_connection {
    is_manual_connection           = false
    name                           = "psc-${module.foundry_ptn.ai_foundry_name}"
    private_connection_resource_id = module.foundry_ptn.ai_foundry_id
    subresource_names              = ["account"]
  }

  private_dns_zone_group {
    name                 = "pe-${module.foundry_ptn.ai_foundry_name}-dns"
    private_dns_zone_ids = local.foundry_ai_foundry.private_dns_zone_resource_ids
  }

  depends_on = [
    time_sleep.ai_foundry_private_endpoint_ready,
    module.private_dns_zones,
    module.hub_vnet_peering
  ]
}

resource "azapi_resource_action" "purge_ai_foundry" {
  count = var.ai_foundry_definition.purge_on_destroy ? 1 : 0

  method      = "DELETE"
  resource_id = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/providers/Microsoft.CognitiveServices/locations/${azurerm_resource_group.this.location}/resourceGroups/${azurerm_resource_group.this.name}/deletedAccounts/${local.ai_foundry_name}"
  type        = "Microsoft.Resources/resourceGroups/deletedAccounts@2021-04-30"
  when        = "destroy"

  depends_on = [time_sleep.purge_ai_foundry_cooldown]
}

resource "time_sleep" "purge_ai_foundry_cooldown" {
  count = var.ai_foundry_definition.purge_on_destroy ? 1 : 0

  destroy_duration = "900s" # 10m

  depends_on = [module.ai_lz_vnet]
}
