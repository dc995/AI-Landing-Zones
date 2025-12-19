# Azure AI Search Banking Baseline (AI Foundry Agents Dependency)

Azure AI Foundry Agents are approved for banking workloads when their dependencies satisfy **private networking**, **customer-managed encryption**, **scalable capacity**, and **enterprise SLAs**. The Azure AI Search service therefore **must run on the Standard SKU (S1 or higher)** so it can deliver:

- **Private endpoints + Private DNS integration** to keep all agent metadata access on the spoke VNet.
- **Customer-managed key enforcement** so every encryptable object inherits the bank-owned HSM key hierarchy.
- **Elastic replicas/partitions** that can scale with vector growth without disruptive migrations.
- **Financially backed SLAs (99.9%)** once two or more replicas are configured, aligning with HA/DR expectations for downstream regulated workloads.

Lower tiers (Free/Basic) omit these capabilities, so they are unsuitable for this reference landing zone and are treated as non-compliant exceptions.

## Minimum Viable Production Configuration

| Setting | Banking Baseline | Rationale |
| --- | --- | --- |
| `sku` | `standard` (S1+) | Enables Private Endpoints, CMK enforcement, scale-out, SLA |
| `replica_count` | `1` (dev) / `2` (qa, prd) | Dev may optimize cost; QA/Prod must meet 99.9% SLA + HA/DR targets |
| `partition_count` | `1` (scale as vectors grow) | Keeps cost low initially; monitor <15 GB/partition |
| `hosting_mode` | `default` | Evenly spreads replicas across fault domains |
| `semantic_search` | `disabled` by default | Reduce storage; enable later if retrieval quality demands |
| `customer_managed_key_enforcement_enabled` | `true` | Forces all encryptable objects to reference CMK |
| `private_endpoint` | Required | Locks the service inside `snet-privateendpoints` and Private DNS |

> Dev environments can temporarily run a single replica, but QA/Prod must stay at ≥2 replicas to preserve banking HA/DR commitments. Adjust replicas/partitions through Terraform variables tied to capacity planning KPIs. When vector stores exceed 15 GB/partition, scale partitions before throughput degrades.

### Why Standard SKU Meets Banking Requirements

1. **Network Isolation** – Standard exposes the private endpoint surface area required for split-brain DNS, ExpressRoute/VPN integration, and NSG monitoring.
2. **Encryption Ownership** – CMK enforcement is available only in Standard, allowing us to require bank-owned HSM keys for every index, data source, and skillset.
3. **Scale Without Rebuilds** – Additional replicas and partitions can be added in-place, letting AI Foundry agents expand vector stores without re-creating services.
4. **Operational SLAs** – Banking workloads expect 99.9% availability; Standard delivers this once two replicas are present, satisfying HA/DR evidence expectations.

### Regulated Rollout Posture


## Sandbox Variant (Optional)

- **Intent**: Allow experimentation, validation, and troubleshooting without invoking full banking CMK/HA requirements.
- **Key Characteristics**:
  - CMK: Optional; resources may rely on platform-managed keys while maintaining private endpoints and diagnostic logging.
  - Networking: Add `snet-bastion` for Azure Bastion (or jump VM) plus reserve extra address space (`/24`+) for temporary workloads.
  - Access: Bastion provides reach to all private endpoints for validation/testing; NSGs should allow limited operator IP ranges.
  - Scale: AI Search replicas may run at `1`; partitions still monitored for vector growth.
- **Promotion Guardrails**: Before moving sandbox workloads to QA/Prod, enable CMK, scale replicas to ≥2, remove/lock down Bastion, and rerun security scans/evidence collection.

## Operational Guardrails

1. **Identity & CMK**: Use a system-assigned identity on the Search service, grant Key Vault `wrap/unwrap/get`, and create CMKs after the Key Vault private endpoint + DNS links are active (fail-closed chain).
2. **Network Isolation**: Add `privatelink.search.windows.net` DNS zone and conditional forwarders to on-prem servers. Use NSG flow logs + Azure Monitor to evidence inbound calls from Horizon Team Jenkins runners only.
3. **Diagnostics & Locks**: Stream `OperationLogs`, `Audit`, and `AllMetrics` categories to the CMK-enabled storage account, and protect the Search service with a `CanNotDelete` management lock.
4. **CAF/WAF Alignment**: Tag resources with compliance metadata, ensure Terraform plan evidence is captured, and keep the service inside the same spoke VNet as the AI Foundry workspace for minimal blast radius.

## Terraform Reference Block

```hcl
resource "azurerm_search_service" "banking_ai_search" {
  name                                    = local.naming.search
  resource_group_name                     = azurerm_resource_group.main.name
  location                                = azurerm_resource_group.main.location
  sku                                     = "standard"
  replica_count                           = var.search_replica_count
  partition_count                         = var.search_partition_count
  hosting_mode                            = "default"
  semantic_search                         = "disabled"
  customer_managed_key_enforcement_enabled = true

  identity {
    type = "SystemAssigned"
  }

  tags = merge(local.common_tags, {
    workload   = "ai-foundry-agent"
    tier       = "search"
    compliance = "banking"
  })

  depends_on = [
    azurerm_key_vault_key.cmk,
    azurerm_role_assignment.uami_crypto_user
  ]
}

resource "azurerm_key_vault_key" "cmk" {
  name         = "${local.prefix}-search-cmk"
  key_vault_id = azurerm_key_vault.main.id
  key_type     = "RSA"
  key_size     = 3072

  depends_on = [
    azurerm_private_endpoint.keyvault,
    azurerm_private_dns_zone_virtual_network_link.keyvault
  ]
}

resource "azurerm_key_vault_access_policy" "search" {
  key_vault_id = azurerm_key_vault.main.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = azurerm_search_service.banking_ai_search.identity.principal_id

  key_permissions = ["wrapKey", "unwrapKey", "get"]
}

resource "azurerm_private_endpoint" "search_pe" {
  name                = "${local.prefix}-search-pe-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  subnet_id           = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = "${local.prefix}-search-psc-${var.environment}"
    private_connection_resource_id = azurerm_search_service.banking_ai_search.id
    subresource_names              = ["searchService"]
  }

  private_dns_zone_group {
    name                 = "search-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["privatelink.search.windows.net"].id]
  }
}
```

## CAF & Well-Architected Alignment

- **Security**: CMK everywhere, private endpoints, and NSG flow logs provide detective + preventive controls.
- **Reliability**: 2 replicas minimum for SLA, management locks, and Terraform evidence preserve stateful services.
- **Operational Excellence**: Single root module with explicit `depends_on` sequences matches the banking Terraform pattern for deterministic runs.
- **Performance Efficiency**: Monitor partition utilization and scale before agent workloads saturate indexes.
- **Cost Optimization**: Start with S1 tier and scale replicas instead of partitions for read-heavy workloads; reevaluate when embeddings exceed partition thresholds.

> Actual index-level encryption metadata still needs to be applied through SDK/CLI automation invoked by the Horizon Team Jenkins pipeline. Terraform enforces the mandatory guardrails and blocks non-compliant deployments.
