module "naming" {
  source  = "Azure/naming/azurerm"
  version = "0.3.0"
}

# Get the deployer IP address to allow for public write to the key vault. This is to make sure the tests run.
# In practice your deployer machine will be on a private network and this will not be required.
data "http" "ip" {
  url = "https://api.ipify.org/"
  retry {
    attempts     = 5
    max_delay_ms = 1000
    min_delay_ms = 500
  }
}

locals {
  key_vault_static_ip_rules = [
    "52.177.6.198/32",
    "52.167.112.163/32",
    "52.177.6.190/32",
    "52.167.115.14/32"
  ]
  key_vault_dynamic_ip_rule = trimspace(data.http.ip.response_body) != "" ? "${trimspace(data.http.ip.response_body)}/32" : null
  key_vault_ip_rules = distinct(
    compact(
      concat(
        local.key_vault_static_ip_rules,
        var.key_vault_additional_ip_rules,
        local.key_vault_dynamic_ip_rule != null ? [local.key_vault_dynamic_ip_rule] : []
      )
    )
  )
}

module "test" {
  source = "./modules/avm-ptn-aiml-landing-zone"

  location = var.location #driven by azd env/TF_VAR_location for sandbox deployments.
  //  resource_group_name = "ai-lz-rg-standalone-${substr(module.naming.unique-seed, 0, 5)}"
  resource_group_name = var.resource_group_name
  vnet_definition = {
    name          = var.vnet_name
    address_space = var.vnet_address_space # has to be out of 192.168.0.0/16 currently. Other RFC1918 not supported for foundry capabilityHost injection.
  }
  ai_foundry_definition = {
    purge_on_destroy = true
    ai_foundry = {
      create_ai_agent_service = true
    }
    ai_model_deployments = {
      "gpt-4o" = {
        name = "gpt-4.1"
        model = {
          format  = "OpenAI"
          name    = "gpt-4.1"
          version = "2025-04-14"
        }
        scale = {
          type     = "GlobalStandard"
          capacity = 1
        }
      }
    }
    ai_projects = {
      project_1 = {
        name                       = "project-1"
        description                = "Project 1 description"
        display_name               = "Project 1 Display Name"
        create_project_connections = true
        cosmos_db_connection = {
          new_resource_map_key = "this"
        }
        ai_search_connection = {
          new_resource_map_key = "this"
        }
        storage_account_connection = {
          new_resource_map_key = "this"
        }
      }
    }
    ai_search_definition = {
      this = {
        enable_diagnostic_settings               = false
        customer_managed_key_enforcement_enabled = var.enable_customer_managed_keys
      }
    }
    cosmosdb_definition = {
      this = {
        enable_diagnostic_settings = false
        consistency_level          = "Session"
        customer_managed_key = var.enable_customer_managed_keys ? {
          key_name = var.customer_managed_key_name
        } : null
      }
    }
    key_vault_definition = {
      this = {
        enable_diagnostic_settings = false
        customer_managed_key = var.enable_customer_managed_keys ? {
          key_name = var.customer_managed_key_name
        } : null
      }
    }

    storage_account_definition = {
      this = {
        enable_diagnostic_settings = false
        shared_access_key_enabled  = false
        customer_managed_key = var.enable_customer_managed_keys ? {
          key_name = var.customer_managed_key_name
        } : null
        endpoints = {
          blob = {
            type = "blob"
          }
        }
      }
    }
  }
  app_gateway_definition = {
    deploy = false

    backend_address_pools = {
      example_pool = {
        name = "example-backend-pool"
      }
    }

    backend_http_settings = {
      example_http_settings = {
        name     = "example-http-settings"
        port     = 80
        protocol = "Http"
      }
    }

    frontend_ports = {
      example_frontend_port = {
        name = "example-frontend-port"
        port = 80
      }
    }

    http_listeners = {
      example_listener = {
        name               = "example-listener"
        frontend_port_name = "example-frontend-port"
      }
    }

    request_routing_rules = {
      example_rule = {
        name                       = "example-rule"
        rule_type                  = "Basic"
        http_listener_name         = "example-listener"
        backend_address_pool_name  = "example-backend-pool"
        backend_http_settings_name = "example-http-settings"
        priority                   = 100
      }
    }
  }
  bastion_definition = {
    sku               = "Standard"
    tunneling_enabled = true
  }
  container_app_environment_definition = {
    enable_diagnostic_settings = false
  }
  buildvm_definition = {
    sku                        = "Standard_DS2_v2"
    zonal_deployment_enabled   = false
    encryption_at_host_enabled = false
  }
  jumpvm_definition = {
    sku                        = "Standard_DS2_v2"
    zonal_deployment_enabled   = false
    encryption_at_host_enabled = false
  }
  enable_telemetry           = var.enable_telemetry
  flag_platform_landing_zone = true
  genai_container_registry_definition = {
    enable_diagnostic_settings = false
  }
  genai_cosmosdb_definition = {
    enable_diagnostic_settings = false
    customer_managed_key = var.enable_customer_managed_keys ? {
      key_name = var.customer_managed_key_name
    } : null
  }
  genai_key_vault_definition = {
    #this is for AVM testing purposes only. Doing this as we don't have an easy for the test runner to be privately connected for testing.
    public_network_access_enabled = true
    customer_managed_key = var.enable_customer_managed_keys ? {
      key_name = var.customer_managed_key_name
    } : null
    network_acls = {
      bypass   = "AzureServices"
      ip_rules = local.key_vault_ip_rules
    }
  }
  genai_storage_account_definition = {
    enable_diagnostic_settings = false
    customer_managed_key = var.enable_customer_managed_keys ? {
      key_name = var.customer_managed_key_name
    } : null
  }
  ks_ai_search_definition = {
    enable_diagnostic_settings = false
  }
}