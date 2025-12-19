# GitHub Copilot Instructions

---
description: Banking-grade Terraform patterns for secure Azure AI landing zones
applyTo: '**/*.tf'
---

## 🧠 Context

- **Project Type**: Azure AI Landing Zone / Banking Infrastructure
- **Compliance**: Banking regulations, Zero Trust, Fail-Closed Design
- **Language / Tool**: Terraform (HashiCorp)
- **Cloud Provider**: Azure (AzureRM provider)
- **Architecture**: Single Root Module / Private-Only Data Plane / Customer-Managed Keys
- **Execution**: On-Premises via Horizon Team Jenkins pipeline with Hybrid Connectivity (pipeline assets live under `pipelines/`)

## 🔧 Banking-Specific Terraform Patterns

### Single Root Module Pattern

- **Use ONE Terraform root module** with all resources defined in a single directory
- **NO nested modules initially** - simplicity and deterministic ordering first
- **Explicit dependency chains** using `depends_on` for audit trail and compliance
- **Single `terraform apply`** execution from on-premises Horizon Team Jenkins runner
- All resources orchestrated in one plan/apply cycle for atomic deployments

**Rationale**: Banking compliance requires deterministic, auditable infrastructure deployment with clear dependency chains and zero external choreography.

### Execution Sequence (Deterministic Ordering)

Follow this exact provisioning order using explicit `depends_on`:

**Phase 1: Foundation**
1. Resource Group
2. Virtual Network + Subnets
3. Network Security Groups
4. Private DNS Zones
5. VNet Links (DNS zones → VNet)

**Phase 2: Key Vault (Private-Only)**
6. Key Vault (with `public_network_access_enabled = false`)
7. Key Vault Private Endpoint
8. Private DNS A Record for Key Vault

**Phase 3: Identity & CMK**
9. User-Assigned Managed Identity (UAMI) for storage CMK
10. Key Vault Key (CMK) - **depends on PE + DNS**
11. Role Assignment (UAMI → Key Vault Crypto User)

**Phase 4: Data-Plane Resources**
12. Storage Account with CMK at creation
13. Storage Private Endpoint + DNS A Record
14. Azure OpenAI with private endpoint
15. Azure OpenAI Private Endpoint + DNS A Record

**Phase 5: Monitoring & Compliance**
16. VNet Flow Logs (→ CMK-encrypted storage)
17. Diagnostic Settings (all resources)
18. Resource Locks (Key Vault, Storage, VNet)

### Customer-Managed Keys (CMK) Pattern

**Always use UAMI to break circular dependencies:**

```hcl
# ✅ CORRECT: UAMI breaks the circular dependency
resource "azurerm_user_assigned_identity" "storage_cmk" {
  name                = "${var.prefix}-storage-cmk-uami"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
}

# Key Vault Key created AFTER private endpoint is ready
resource "azurerm_key_vault_key" "cmk" {
  name         = "${var.prefix}-cmk"
  key_vault_id = azurerm_key_vault.main.id
  key_type     = "RSA"
  key_size     = 3072
  
  depends_on = [
    azurerm_private_dns_zone_virtual_network_link.keyvault,
    azurerm_private_endpoint.keyvault
  ]
}

# Grant UAMI access to key BEFORE storage creation
resource "azurerm_role_assignment" "uami_crypto_user" {
  scope                = azurerm_key_vault_key.cmk.id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.storage_cmk.principal_id
}

# Storage with CMK at creation (not post-creation)
resource "azurerm_storage_account" "logs" {
  name                     = var.storage_account_name
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "ZRS"
  
  # Identity for CMK
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.storage_cmk.id]
  }
  
  # CMK at creation
  customer_managed_key {
    key_vault_key_id          = azurerm_key_vault_key.cmk.id
    user_assigned_identity_id = azurerm_user_assigned_identity.storage_cmk.id
  }
  
  # Network rules: default deny
  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
  
  depends_on = [azurerm_role_assignment.uami_crypto_user]
}
```

**❌ AVOID: Post-creation CMK (causes drift and compliance issues)**

### Private Endpoints First Pattern

**Always provision private endpoints BEFORE resources consume them:**

```hcl
# ✅ CORRECT: Private endpoint provisioned first
resource "azurerm_key_vault" "main" {
  name                       = "${var.prefix}-kv"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "premium"  # HSM-backed for banking
  
  # Zero public exposure
  public_network_access_enabled = false
  
  # Compliance requirements
  soft_delete_retention_days    = 90
  purge_protection_enabled      = true
  enable_rbac_authorization     = true
}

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
  
  private_dns_zone_group {
    name                 = "keyvault-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.keyvault.id]
  }
}

# DNS must be ready BEFORE Key Vault key creation
resource "azurerm_private_dns_zone_virtual_network_link" "keyvault" {
  name                  = "${var.prefix}-kv-vnet-link"
  resource_group_name   = azurerm_resource_group.main.name
  private_dns_zone_name = azurerm_private_dns_zone.keyvault.name
  virtual_network_id    = azurerm_virtual_network.main.id
}

# Key created AFTER PE + DNS are ready
resource "azurerm_key_vault_key" "cmk" {
  name         = "${var.prefix}-cmk"
  key_vault_id = azurerm_key_vault.main.id
  key_type     = "RSA"
  key_size     = 3072
  
  depends_on = [
    azurerm_private_endpoint.keyvault,
    azurerm_private_dns_zone_virtual_network_link.keyvault
  ]
}
```

### Zero Public Exposure Enforcement

**Every PaaS resource must have:**
- `public_network_access_enabled = false` OR
- `network_rules { default_action = "Deny" }`
- Private endpoint in dedicated subnet
- Private DNS zone with VNet link

```hcl
# ✅ CORRECT: Zero public exposure
resource "azurerm_cognitive_account" "openai" {
  name                = "${var.prefix}-openai"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  kind                = "OpenAI"
  sku_name            = "S0"
  
  # Zero public exposure
  public_network_access_enabled = false
  
  # CMK encryption
  customer_managed_key {
    key_vault_key_id   = azurerm_key_vault_key.cmk.id
    identity_client_id = azurerm_user_assigned_identity.openai_cmk.client_id
  }
  
  identity {
    type = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.openai_cmk.id]
  }
}
```

### Fail-Closed Design

**Use explicit depends_on chains** to ensure that if any step fails, the entire apply fails atomically:

```hcl
# Each resource explicitly depends on prerequisites
resource "azurerm_monitor_diagnostic_setting" "vnet_flow" {
  name               = "${var.prefix}-vnet-flows"
  target_resource_id = azurerm_virtual_network.main.id
  storage_account_id = azurerm_storage_account.logs.id
  
  enabled_log {
    category = "FlowLog"
  }
  
  metric {
    category = "AllMetrics"
  }
  
  # Fail-closed: If storage fails, diagnostic settings cannot be created
  depends_on = [
    azurerm_storage_account.logs,
    azurerm_private_endpoint.storage
  ]
}
```

### Banking Compliance Requirements

**Resource Locks:**
```hcl
resource "azurerm_management_lock" "keyvault" {
  name       = "${var.prefix}-kv-lock"
  scope      = azurerm_key_vault.main.id
  lock_level = "CanNotDelete"
  notes      = "Prevent accidental deletion of Key Vault"
}
```

**Diagnostic Settings (Required on ALL resources):**
```hcl
resource "azurerm_monitor_diagnostic_setting" "keyvault" {
  name               = "${var.prefix}-kv-diag"
  target_resource_id = azurerm_key_vault.main.id
  storage_account_id = azurerm_storage_account.logs.id
  
  enabled_log {
    category = "AuditEvent"
  }
  
  metric {
    category = "AllMetrics"
  }
}
```

**Tagging Strategy:**
```hcl
locals {
  common_tags = {
    project     = var.project_name
    environment = var.environment
    owner       = var.owner_email
    cost_center = var.cost_center
    compliance  = "banking-regulated"
    managed_by  = "terraform"
  }
}

resource "azurerm_resource_group" "main" {
  name     = "${var.prefix}-rg"
  location = var.location
  tags     = local.common_tags
}
```

## 🚫 Patterns to Avoid

- ❌ **NO nested modules** - Use single root module for deterministic ordering
- ❌ **NO post-creation CMK** - Apply CMK at resource creation time
- ❌ **NO public endpoints** - All data-plane access via private endpoints only
- ❌ **NO hardcoded values** - Use variables and locals
- ❌ **NO `count` or `for_each` for critical resources** - Use explicit resources for audit trail
- ❌ **NO Azure Policy exemptions** - Fix the code to comply
- ❌ **NO manual resource creation** - Everything must be in Terraform state

## 🧪 Banking-Specific Testing

**Pre-Apply Validation:**
```bash
# Terraform validation
terraform validate
terraform fmt -check

# Security scans (fail-closed)
tflint --recursive
tfsec . --format json > tfsec-results.json
checkov -d . --framework terraform --output json > checkov-results.json

# Policy-as-code validation
conftest test . --policy policy/ --output json > conftest-results.json

# Exit if any scan fails
if [ $? -ne 0 ]; then
  echo "❌ Security validation failed. Deployment blocked."
  exit 1
fi
```

**Post-Apply Validation:**
```powershell
# Verify private DNS resolution from on-prem
nslookup <keyvault-name>.vault.azure.net
# Should resolve to 10.x.x.x (private IP)

# Verify no public access
az keyvault show --name <keyvault-name> --query "properties.publicNetworkAccess"
# Should return: "Disabled"

# Verify CMK encryption
az storage account show --name <storage-name> --query "encryption.keySource"
# Should return: "Microsoft.Keyvault"
```

## 📁 File Organization

```
terraform/
├── main.tf                  # Provider and backend config
├── variables.tf             # All input variables
├── locals.tf                # Naming conventions, common tags
├── network.tf               # VNet, subnets, NSGs, DNS zones
├── keyvault.tf              # Key Vault, private endpoint, DNS
├── identity.tf              # User-Assigned Managed Identities
├── keys.tf                  # CMK keys and role assignments
├── storage.tf               # Storage accounts with CMK
├── openai.tf                # Azure OpenAI with private endpoint
├── monitoring.tf            # Diagnostic settings, flow logs
├── security.tf              # Resource locks, Azure Policy assignments
├── outputs.tf               # Output values for integration
└── terraform.tfvars         # Environment-specific values
```

## 🔁 Evidence & Audit Trail

**Generate evidence bundle after every apply:**
```bash
# Save plan for approval
terraform plan -out=tfplan
terraform show -json tfplan > evidence/plan-$(date +%Y%m%d-%H%M%S).json

# Apply and capture logs
terraform apply tfplan 2>&1 | tee evidence/apply-$(date +%Y%m%d-%H%M%S).log

# Capture state snapshot
terraform show -json > evidence/state-$(date +%Y%m%d-%H%M%S).json
```

## 🧪 Sandbox Mode (Optional)

- **Purpose**: Provide an experimentation tier that mirrors the landing zone but relaxes CMK/HA mandates for cost and agility.
- **Enablement**: Gate via a variable such as `var.compliance_mode` (`"sandbox"`, `"qa"`, `"prod"`). Default to banking rules; engineers must explicitly opt into sandbox.
- **Relaxations**:
  - CMK enforcement can be disabled (`enable_cmk = false`), relying on platform-managed keys while private endpoints remain in place.
  - Azure AI Search replicas may drop to `1`, and diagnostic retention windows can shrink.
  - Deploy Azure Bastion (or a hardened jump VM) inside `snet-bastion` for operator access, plus an experimentation subnet (e.g., `snet-sandbox-tools`).
- **Guardrails**:
  - Keep public network access disabled for all PaaS resources and continue capturing diagnostics.
  - Tag all sandbox assets clearly (e.g., `compliance = "sandbox"`) and retain Terraform evidence for promotion.
  - Maintain a migration checklist (enable CMK, scale replicas, remove Bastion if not approved) before moving workloads into QA/Prod.

## 📚 References

- [Terraform AzureRM Provider](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)
- [Azure Key Vault Premium/HSM](https://learn.microsoft.com/azure/key-vault/general/overview)
- [Azure Private Endpoints](https://learn.microsoft.com/azure/private-link/private-endpoint-overview)
- [Azure Private DNS Zones](https://learn.microsoft.com/azure/dns/private-dns-overview)
- [Customer-Managed Keys](https://learn.microsoft.com/azure/storage/common/customer-managed-keys-overview)
- [Banking Well-Architected Framework](https://learn.microsoft.com/azure/well-architected/)
