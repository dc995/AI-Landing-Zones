# GitHub Copilot Instructions

---
description: Azure landing zone architecture with hybrid connectivity and on-premises execution
applyTo: '**/*.tf'
---

## 🧠 Context

- **Project Type**: Azure AI Landing Zone (Spoke VNet Architecture)
- **Connectivity**: Hybrid Cloud (On-Premises ↔ Azure via VPN/ExpressRoute)
- **Execution**: On-premises Jenkins DevOps Platform (pipeline samples stored under `pipelines/`)
- **Architecture**: Hub-Spoke / Private Endpoints / Zero Public Exposure
- **DNS**: Split-brain DNS with conditional forwarders to Azure Private DNS
- **AI Workload Scope**: Azure AI Foundry **Agents** only; no public endpoints, no internet egress, and Azure AI Search is provisioned strictly as the agent dependency

## 🤖 AI Foundry Agent Boundary

- **Allowed services**: Azure AI Foundry project (Agents feature set), Azure AI Search (vector store + metadata), Azure OpenAI resource, Key Vault, Storage (logs + evidence), Log Analytics, Monitor, Private DNS, and networking primitives documented below.
- **Disallowed services**: Azure AI Foundry Prompt Flow, Managed compute, Azure Machine Learning, public web apps, or any service that introduces outbound internet connectivity beyond required control plane endpoints.
- **CAF & WAF alignment**: Network isolation, identity separation (workload UAMI + pipeline MI), and data security pillars from the Cloud Adoption Framework and the Well-Architected Framework must be explicitly captured as Terraform dependencies.
- **Agent runtime**: Runbooks or pipelines trigger agent executions through private endpoints exposed by Azure AI Foundry; no direct browser interaction is expected in production.
- **Dependency rule**: Every Azure AI Foundry agent must point to an Azure AI Search instance inside the same spoke VNet and secured with CMK, even if the agent relies primarily on Azure OpenAI grounding data elsewhere.

## 🔍 Azure AI Search Dependency (Banking Baseline)

Azure AI Search is a **mandatory** dependency for Azure AI Foundry Agents in this landing zone. Banking constraints require:

1. **Minimum SKU**: `standard` (S1+) to unlock private endpoints, CMK enforcement, and 99.9% SLA with ≥2 replicas.
2. **Zero public exposure**: Private endpoint in `snet-privateendpoints`, DNS zones `privatelink.search.windows.net`, and `public_network_access_enabled = false` via Terraform once the feature is available (otherwise enforce firewall rules with `network_rule_set`).
3. **CMK enforcement**: `customer_managed_key_enforcement_enabled = true` and service identity granted to the CMK in Key Vault (same break-glass pattern described in the banking Terraform instructions).
4. **Right-size replicas/partitions**: Start with 2 replicas / 1 partition for production agents to satisfy SLA + throughput; scale partitions when vectors exceed 15 GB per partition.
5. **Diagnostics + locks**: Stream Search service logs to the CMK-backed storage account, enable resource locks, and capture evidence in Terraform outputs for audit.

```hcl
resource "azurerm_search_service" "agent_search" {
  name                                    = "${local.prefix}-search-${var.environment}"
  resource_group_name                     = azurerm_resource_group.main.name
  location                                = azurerm_resource_group.main.location
  sku                                     = "standard"
  replica_count                           = 2
  partition_count                         = 1
  hosting_mode                            = "default"
  semantic_search                         = "disabled"
  customer_managed_key_enforcement_enabled = true

  identity {
    type = "SystemAssigned"
  }

  tags = merge(local.common_tags, {
    compliance  = "banking"
    workload    = "ai-foundry-agent"
  })

  depends_on = [
    azurerm_key_vault_key.cmk,
    azurerm_role_assignment.uami_crypto_user
  ]
}

resource "azurerm_private_endpoint" "search" {
  name                = "${local.prefix}-search-pe-${var.environment}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  subnet_id           = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = "${local.prefix}-search-psc-${var.environment}"
    private_connection_resource_id = azurerm_search_service.agent_search.id
    subresource_names              = ["searchService"]
  }

  private_dns_zone_group {
    name                 = "search-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["privatelink.search.windows.net"].id]
  }
}
```

> **Note**: Terraform currently manages CMK enforcement and private networking. Index-level encryption metadata is still supplied through downstream SDK/CLI workflows triggered by on-premises Jenkins pipelines that live under `pipelines/`.

## 🏗️ Landing Zone Architecture

### Spoke VNet Pattern

This is a **spoke VNet** that connects to an existing hub VNet or on-premises network via VPN Gateway or ExpressRoute:

```
┌─────────────────────────────────────────────────────────────┐
│ On-Premises Network                                         │
│ ┌─────────────────┐         ┌──────────────────┐          │
│ │ On-Premises Jenkins Runner  │────────▶│ Corporate Proxy  │          │
│ │ (Terraform)     │         │ (8080)           │          │
│ └─────────────────┘         └──────────────────┘          │
│         │                            │                      │
│         │                            ▼                      │
│         │                    ┌──────────────┐              │
│         │                    │ Azure ARM    │ (Control     │
│         │                    │ API          │  Plane)      │
│         │                    └──────────────┘              │
│         │                                                   │
│         ▼ (VPN/ExpressRoute - Data Plane)                  │
└─────────┼───────────────────────────────────────────────────┘
          │
          │
┌─────────▼─────────────────────────────────────────────────┐
│ Azure - Spoke VNet (10.100.0.0/16)                        │
│                                                            │
│ ┌────────────────────────────────────────────────┐       │
│ │ snet-privateendpoints (10.100.1.0/27)         │       │
│ │   ├─ Key Vault PE (10.100.1.4)                │       │
│ │   ├─ Storage PE (10.100.1.5)                  │       │
│ │   └─ Azure OpenAI PE (10.100.1.6)             │       │
│ └────────────────────────────────────────────────┘       │
│                                                            │
│ ┌────────────────────────────────────────────────┐       │
│ │ Azure Private DNS Zones                        │       │
│ │   ├─ privatelink.vaultcore.azure.net          │       │
│ │   ├─ privatelink.blob.core.windows.net        │       │
│ │   └─ privatelink.openai.azure.com             │       │
│ └────────────────────────────────────────────────┘       │
│                                                            │
│ ┌────────────────────────────────────────────────┐       │
│ │ PaaS Resources (Private-Only)                  │       │
│ │   ├─ Key Vault (Premium/HSM)                   │       │
│ │   ├─ Storage Account (ZRS + CMK)               │       │
│ │   └─ Azure OpenAI (S0 + CMK)                   │       │
│ └────────────────────────────────────────────────┘       │
└────────────────────────────────────────────────────────────┘
```

### Subnet Structure

**Minimum 3 subnets required:**

1. **snet-privateendpoints** (10.100.1.0/27 = 32 IPs)
   - Hosts all private endpoints
   - NSG: Allow inbound from on-prem IP ranges
   - Minimum /27 for production (supports ~27 private endpoints)
   - Scale to /26 (64 IPs) if many services planned

2. **snet-ai-services** (10.100.2.0/24 = 256 IPs)
   - Reserved for future compute (if needed)
   - Currently unused (no cloud compute per requirements)
   - NSG: Default deny all

3. **snet-management** (10.100.3.0/27 = 32 IPs)
   - For future management/monitoring tools
   - Jump boxes, Azure Bastion, monitoring agents
   - NSG: Restricted access

4. **GatewaySubnet** (10.100.255.0/27)
   - Only if VPN Gateway in this VNet (not hub)
   - Required naming: Must be "GatewaySubnet"

### Network Security Groups (NSGs)

**snet-privateendpoints NSG:**
```hcl
resource "azurerm_network_security_group" "private_endpoints" {
  name                = "${var.prefix}-pe-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  
  # Allow inbound from on-prem IP ranges
  security_rule {
    name                       = "AllowOnPremInbound"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefixes    = var.onprem_ip_ranges  # e.g., ["192.168.0.0/16"]
    destination_address_prefix = "VirtualNetwork"
  }
  
  # Default deny all other inbound
  security_rule {
    name                       = "DenyAllInbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

# Enable NSG Flow Logs
resource "azurerm_network_watcher_flow_log" "pe_nsg" {
  name                 = "${var.prefix}-pe-nsg-flow"
  network_watcher_name = azurerm_network_watcher.main.name
  resource_group_name  = azurerm_network_watcher.main.resource_group_name
  
  network_security_group_id = azurerm_network_security_group.private_endpoints.id
  storage_account_id        = azurerm_storage_account.logs.id
  enabled                   = true
  
  retention_policy {
    enabled = true
    days    = 90
  }
  
  traffic_analytics {
    enabled               = true
    workspace_id          = azurerm_log_analytics_workspace.main.workspace_id
    workspace_region      = azurerm_log_analytics_workspace.main.location
    workspace_resource_id = azurerm_log_analytics_workspace.main.id
  }
}
```

## 🌐 Private DNS Zones

### Required Private DNS Zones

**Always create these zones with VNet links:**

```hcl
locals {
  private_dns_zones = [
    "privatelink.vaultcore.azure.net",          # Key Vault
    "privatelink.blob.core.windows.net",        # Storage - Blob
    "privatelink.file.core.windows.net",        # Storage - File
    "privatelink.queue.core.windows.net",       # Storage - Queue
    "privatelink.table.core.windows.net",       # Storage - Table
    "privatelink.openai.azure.com",             # Azure OpenAI
    "privatelink.cognitiveservices.azure.com",  # Cognitive Services
    "privatelink.search.windows.net"            # Azure AI Search
  ]
}

resource "azurerm_private_dns_zone" "zones" {
  for_each            = toset(local.private_dns_zones)
  name                = each.value
  resource_group_name = azurerm_resource_group.main.name
}

resource "azurerm_private_dns_zone_virtual_network_link" "links" {
  for_each              = toset(local.private_dns_zones)
  name                  = "${var.prefix}-${each.value}-link"
  resource_group_name   = azurerm_resource_group.main.name
  private_dns_zone_name = azurerm_private_dns_zone.zones[each.value].name
  virtual_network_id    = azurerm_virtual_network.main.id
  registration_enabled  = false
}
```

### On-Premises DNS Integration

**On-premises DNS servers must have conditional forwarders:**

```
# On-Prem DNS Server Configuration (NOT Terraform - manual setup)
Zone: privatelink.vaultcore.azure.net
Forward to: 168.63.129.16 (Azure DNS)
Route: Via VPN/ExpressRoute

Zone: privatelink.blob.core.windows.net
Forward to: 168.63.129.16 (Azure DNS)
Route: Via VPN/ExpressRoute

Zone: privatelink.openai.azure.com
Forward to: 168.63.129.16 (Azure DNS)
Route: Via VPN/ExpressRoute

Zone: privatelink.search.windows.net
Forward to: 168.63.129.16 (Azure DNS)
Route: Via VPN/ExpressRoute
```

**Validation from on-prem:**
```powershell
# From on-prem machine (e.g., on-premises Jenkins runner)
nslookup kv-prod-001.vault.azure.net
# Should resolve to: 10.100.1.4 (private IP in Azure VNet)

# If resolves to public IP (e.g., 52.x.x.x), DNS forwarders are not working
```

## 🔐 Private Endpoint Pattern

**Every PaaS resource needs a private endpoint:**

```hcl
resource "azurerm_private_endpoint" "keyvault" {
  name                = "${var.prefix}-kv-pe"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  
  private_service_connection {
    name                           = "${var.prefix}-kv-psc"
    private_connection_resource_id = azurerm_key_vault.main.id
    is_manual_connection           = false
    subresource_names              = ["vault"]
  }
  
  # Automatic DNS registration
  private_dns_zone_group {
    name                 = "keyvault-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["privatelink.vaultcore.azure.net"].id]
  }
  
  tags = local.common_tags
}
```

**Subresource names by service:**

| Service | Subresource Name |
|---------|------------------|
| Key Vault | `vault` |
| Storage Account (Blob) | `blob` |
| Storage Account (File) | `file` |
| Azure OpenAI | `account` |
| Cognitive Services | `account` |
| Azure AI Search | `searchService` |

## 🔗 Hybrid Connectivity

### VPN Gateway Integration

**If VPN Gateway is in this spoke VNet:**

```hcl
resource "azurerm_subnet" "gateway" {
  name                 = "GatewaySubnet"  # Must be this exact name
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.100.255.0/27"]
}

resource "azurerm_public_ip" "vpn_gateway" {
  name                = "${var.prefix}-vpngw-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_virtual_network_gateway" "vpn" {
  name                = "${var.prefix}-vpngw"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  
  type     = "Vpn"
  vpn_type = "RouteBased"
  
  active_active = false
  enable_bgp    = true
  sku           = "VpnGw2"
  
  ip_configuration {
    name                          = "vnetGatewayConfig"
    public_ip_address_id          = azurerm_public_ip.vpn_gateway.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway.id
  }
}

resource "azurerm_local_network_gateway" "onprem" {
  name                = "${var.prefix}-lng-onprem"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  gateway_address     = var.onprem_vpn_gateway_ip
  address_space       = var.onprem_address_spaces  # e.g., ["192.168.0.0/16"]
}

resource "azurerm_virtual_network_gateway_connection" "onprem" {
  name                = "${var.prefix}-vpn-connection"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  
  type                       = "IPsec"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.vpn.id
  local_network_gateway_id   = azurerm_local_network_gateway.onprem.id
  
  shared_key = var.vpn_shared_key  # Store in Key Vault or on-premises Jenkins secrets
}
```

### ExpressRoute Integration

**If using ExpressRoute (more common for banking):**

```hcl
resource "azurerm_virtual_network_gateway" "er" {
  name                = "${var.prefix}-ergw"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  
  type     = "ExpressRoute"
  vpn_type = "RouteBased"
  sku      = "Standard"  # or ErGw1AZ, ErGw2AZ for availability zones
  
  ip_configuration {
    name                          = "vnetGatewayConfig"
    public_ip_address_id          = azurerm_public_ip.er_gateway.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway.id
  }
}

resource "azurerm_virtual_network_gateway_connection" "er" {
  name                = "${var.prefix}-er-connection"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  
  type                       = "ExpressRoute"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.er.id
  express_route_circuit_id   = var.expressroute_circuit_id
}
```

## 📊 Monitoring & Compliance

### VNet Flow Logs

```hcl
resource "azurerm_network_watcher" "main" {
  name                = "${var.prefix}-nw"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
}

resource "azurerm_network_watcher_flow_log" "vnet" {
  name                 = "${var.prefix}-vnet-flow"
  network_watcher_name = azurerm_network_watcher.main.name
  resource_group_name  = azurerm_network_watcher.main.resource_group_name
  
  network_security_group_id = azurerm_network_security_group.private_endpoints.id
  storage_account_id        = azurerm_storage_account.logs.id
  enabled                   = true
  version                   = 2
  
  retention_policy {
    enabled = true
    days    = 90  # Banking compliance: 90 days minimum
  }
  
  traffic_analytics {
    enabled               = true
    workspace_id          = azurerm_log_analytics_workspace.main.workspace_id
    workspace_region      = azurerm_log_analytics_workspace.main.location
    workspace_resource_id = azurerm_log_analytics_workspace.main.id
    interval_in_minutes   = 10
  }
}
```

### Log Analytics Workspace

```hcl
resource "azurerm_log_analytics_workspace" "main" {
  name                = "${var.prefix}-law"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 90  # Banking compliance: 90 days minimum
  
  tags = local.common_tags
}
```

## 🏷️ Naming Conventions

**Standard naming pattern:**
```
<prefix>-<resource-abbreviation>-<environment>-<instance>

Examples:
- bofa-ai-vnet-prd-001
- bofa-ai-kv-prd-001
- bofa-ai-st-prd-001
- bofa-ai-openai-prd-001
```

**Resource abbreviations:**

| Resource | Abbreviation |
|----------|--------------|
| Virtual Network | `vnet` |
| Subnet | `snet` |
| Network Security Group | `nsg` |
| Key Vault | `kv` |
| Storage Account | `st` (no hyphens, lowercase only) |
| Private Endpoint | `pe` |
| Log Analytics Workspace | `law` |
| Network Watcher | `nw` |

```hcl
locals {
  prefix = "${var.customer}-${var.workload}"  # e.g., "bofa-ai"
  
  naming = {
    vnet                = "${local.prefix}-vnet-${var.environment}-001"
    snet_pe            = "${local.prefix}-snet-pe-${var.environment}-001"
    nsg_pe             = "${local.prefix}-nsg-pe-${var.environment}-001"
    keyvault           = "${local.prefix}kv${var.environment}001"  # No hyphens for KV
    storage            = "${replace(local.prefix, "-", "")}st${var.environment}001"  # No hyphens
    private_endpoint   = "${local.prefix}-pe-${var.environment}-"  # Append service name
    log_analytics      = "${local.prefix}-law-${var.environment}-001"
  }
}
```

## 📚 References

- [Azure Landing Zones](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/landing-zone/)
- [Hub-Spoke Network Topology](https://learn.microsoft.com/azure/architecture/reference-architectures/hybrid-networking/hub-spoke)
- [Azure Private Link](https://learn.microsoft.com/azure/private-link/private-link-overview)
- [Azure Private DNS](https://learn.microsoft.com/azure/dns/private-dns-overview)
- [VPN Gateway](https://learn.microsoft.com/azure/vpn-gateway/vpn-gateway-about-vpngateways)
- [ExpressRoute](https://learn.microsoft.com/azure/expressroute/expressroute-introduction)
- [VNet Flow Logs](https://learn.microsoft.com/azure/network-watcher/network-watcher-nsg-flow-logging-overview)
