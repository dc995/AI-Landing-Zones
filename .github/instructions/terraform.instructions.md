# GitHub Copilot Instructions

---
description: Standard Terraform best practices for cloud infrastructure provisioning
applyTo: '**/*.tf'
---

## 🧠 Context

- **Project Type**: Cloud Infrastructure Provisioning / Platform Engineering
- **Language / Tool**: Terraform (HashiCorp Configuration Language - HCL)
- **Cloud Providers**: Azure (AzureRM) / AWS / GCP / Kubernetes
- **Architecture**: Modular / Multi-environment / Remote State / GitOps

## 🔧 General Guidelines

- Use idiomatic Terraform syntax (`.tf` and `.tfvars` files)
- Follow HCL formatting using `terraform fmt`
- Always declare variable types and add descriptions
- Use `locals` for repeated values and naming conventions
- Use modules to encapsulate reusable infrastructure components
- Keep each resource file small and single-purpose
- Prefer resource-specific files (e.g., `network.tf`, `compute.tf`, `storage.tf`) for clarity
- Use semantic versioning for modules
- Document all modules with `README.md`, `variables.tf`, and `outputs.tf`

## 📁 File Structure

Use this structure as a guide when creating or updating files:

```text
terraform/
  modules/                  # Reusable modules (for future refactoring)
    network/
      main.tf
      variables.tf
      outputs.tf
      README.md
    compute/
    storage/
  
  main.tf                   # Primary resource definitions
  variables.tf              # Input variables with types and descriptions
  locals.tf                 # Local values, naming conventions
  outputs.tf                # Output values
  providers.tf              # Provider configurations
  backend.tf                # Remote state backend configuration
  versions.tf               # Terraform and provider version constraints
  
  network.tf                # Network resources (VNet, subnets, NSGs)
  security.tf               # Security resources (Key Vault, identities)
  storage.tf                # Storage resources
  compute.tf                # Compute resources (if applicable)
  monitoring.tf             # Monitoring and diagnostics
  
  terraform.tfvars          # Variable values (gitignored if sensitive)
  terraform.tfvars.example  # Example variable values
  
  .gitignore                # Ignore .terraform/, *.tfstate, *.tfvars
  README.md                 # Project documentation
```

## 🧶 Patterns

### ✅ Patterns to Follow

**Remote State Management:**
```hcl
# backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-terraform-state-prd"
    storage_account_name = "sttfstateprd001"
    container_name       = "tfstate"
    key                  = "ai-landingzone.tfstate"
    use_azuread_auth     = true
  }
}
```

**Variable Definitions:**
```hcl
# variables.tf
variable "location" {
  description = "Azure region for resource deployment"
  type        = string
  default     = "eastus2"
  
  validation {
    condition     = contains(["eastus2", "westus2", "centralus"], var.location)
    error_message = "Location must be one of: eastus2, westus2, centralus."
  }
}

variable "environment" {
  description = "Environment name (dev, stg, prd)"
  type        = string
  
  validation {
    condition     = contains(["dev", "stg", "prd"], var.environment)
    error_message = "Environment must be dev, stg, or prd."
  }
}

variable "tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default     = {}
}
```

**Locals for Naming Conventions:**
```hcl
# locals.tf
locals {
  prefix = "${var.customer}-${var.workload}"
  
  common_tags = merge(
    var.tags,
    {
      project     = var.project_name
      environment = var.environment
      managed_by  = "terraform"
      created_at  = timestamp()
    }
  )
  
  naming = {
    resource_group = "${local.prefix}-rg-${var.environment}"
    vnet           = "${local.prefix}-vnet-${var.environment}"
    keyvault       = "${local.prefix}kv${var.environment}001"
    storage        = "${replace(local.prefix, "-", "")}st${var.environment}001"
  }
}
```

**Output Values:**
```hcl
# outputs.tf
output "vnet_id" {
  description = "The resource ID of the virtual network"
  value       = azurerm_virtual_network.main.id
}

output "keyvault_uri" {
  description = "The URI of the Key Vault"
  value       = azurerm_key_vault.main.vault_uri
  sensitive   = true
}

output "private_endpoint_ips" {
  description = "Private IP addresses of all private endpoints"
  value = {
    keyvault = azurerm_private_endpoint.keyvault.private_service_connection[0].private_ip_address
    storage  = azurerm_private_endpoint.storage.private_service_connection[0].private_ip_address
  }
}
```

**Resource Tagging:**
```hcl
resource "azurerm_resource_group" "main" {
  name     = local.naming.resource_group
  location = var.location
  tags     = local.common_tags
}

resource "azurerm_virtual_network" "main" {
  name                = local.naming.vnet
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = var.vnet_address_space
  
  tags = merge(
    local.common_tags,
    {
      resource_type = "networking"
    }
  )
}
```

**Use `depends_on` for Explicit Dependencies:**
```hcl
resource "azurerm_key_vault_key" "cmk" {
  name         = "cmk-storage"
  key_vault_id = azurerm_key_vault.main.id
  key_type     = "RSA"
  key_size     = 3072
  
  # Explicit dependency: Key Vault must be accessible via private endpoint
  depends_on = [
    azurerm_private_endpoint.keyvault,
    azurerm_private_dns_zone_virtual_network_link.keyvault
  ]
}
```

**Secure Sensitive Variables:**
```hcl
variable "vpn_shared_key" {
  description = "Shared key for VPN connection"
  type        = string
  sensitive   = true
}

output "keyvault_id" {
  description = "Key Vault resource ID"
  value       = azurerm_key_vault.main.id
  sensitive   = false  # ID is not sensitive
}

output "keyvault_uri" {
  description = "Key Vault URI"
  value       = azurerm_key_vault.main.vault_uri
  sensitive   = true  # URI may contain sensitive info
}
```

### 🚫 Patterns to Avoid

- ❌ **Don't commit `.terraform/` or `.tfstate` files** - Use `.gitignore`
- ❌ **Avoid hardcoding values** - Use variables or locals
- ❌ **Don't use `terraform apply` without reviewing `terraform plan`**
- ❌ **Avoid overly nested or dynamic expressions** that reduce readability
- ❌ **Don't write all resources in a single file** - Split by concern or service
- ❌ **Avoid depending on resource ordering** - Use `depends_on` where required
- ❌ **Don't use `count` or `for_each` with complex conditions** - Keep it simple
- ❌ **Avoid `null` resources for triggers** - Use proper lifecycle rules instead

## 🧪 Testing Guidelines

**Pre-Apply Validation:**
```bash
# Format check
terraform fmt -check -recursive

# Validate syntax and configuration
terraform validate

# Static analysis
tflint --recursive --config .tflint.hcl
tfsec . --format json --out tfsec-results.json
checkov -d . --framework terraform --output json > checkov-results.json

# Generate plan for review
terraform plan -out=tfplan

# Review plan in JSON format
terraform show -json tfplan | jq '.'
```

**CI/CD Pipeline Validation:**
```yaml
# Example GitHub Actions workflow
name: Terraform CI

on:
  pull_request:
    branches: [main]

jobs:
  validate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      
      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v2
        with:
          terraform_version: 1.6.0
      
      - name: Terraform Format
        run: terraform fmt -check -recursive
      
      - name: Terraform Init
        run: terraform init -backend=false
      
      - name: Terraform Validate
        run: terraform validate
      
      - name: TFLint
        uses: terraform-linters/setup-tflint@v3
        with:
          tflint_version: latest
      
      - name: Run TFLint
        run: tflint --recursive
      
      - name: Run tfsec
        uses: aquasecurity/tfsec-action@v1.0.0
        with:
          soft_fail: true
      
      - name: Terraform Plan
        run: terraform plan -no-color
        env:
          ARM_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
          ARM_TENANT_ID: ${{ secrets.AZURE_TENANT_ID }}
          ARM_USE_OIDC: true
```

**Integration Testing (Optional):**
```go
// terratest example (Go)
package test

import (
    "testing"
    "github.com/gruntwork-io/terratest/modules/terraform"
    "github.com/stretchr/testify/assert"
)

func TestTerraformAzureExample(t *testing.T) {
    terraformOptions := &terraform.Options{
        TerraformDir: "../",
        Vars: map[string]interface{}{
            "environment": "test",
            "location":    "eastus2",
        },
    }
    
    defer terraform.Destroy(t, terraformOptions)
    terraform.InitAndApply(t, terraformOptions)
    
    vnetID := terraform.Output(t, terraformOptions, "vnet_id")
    assert.NotEmpty(t, vnetID)
}
```

## 🔁 Iteration & Review

- Review all Copilot-generated code with `terraform validate` and `terraform plan`
- Add inline comments before invoking Copilot to clarify resource behavior
- Refactor repetitive blocks into modules
- Perform manual review of IAM, firewall, or public exposure changes
- Ensure all modules include `README.md`, `variables.tf`, `outputs.tf`
- Use `terraform graph | dot -Tpng > graph.png` to visualize dependencies
- Document any deviations from standard patterns in comments

## 🧩 Example Prompts

- `Copilot, create a Terraform module that provisions an Azure App Service with a storage account and app settings.`
- `Copilot, define input variables for a VPC module with cidr_block and public_subnets.`
- `Copilot, write an output.tf that returns the public IP of an EC2 instance.`
- `Copilot, generate a backend.tf file using Azure Storage Account with locking enabled.`
- `Copilot, write a GitHub Actions workflow that runs terraform fmt, validate, plan on PR.`
- `Copilot, create an Azure Key Vault with private endpoint and diagnostic settings.`
- `Copilot, define locals for resource naming conventions using prefix and environment.`

## 📚 References

- [Terraform Language Docs](https://developer.hashicorp.com/terraform/language)
- [Terraform CLI Command Docs](https://developer.hashicorp.com/terraform/cli/commands)
- [Terraform Registry](https://registry.terraform.io/)
- [Terraform Azure Provider](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [TFLint](https://github.com/terraform-linters/tflint)
- [Checkov](https://www.checkov.io/)
- [tfsec](https://aquasecurity.github.io/tfsec/)
- [Terratest](https://terratest.gruntwork.io/)
- [GitHub Actions for Terraform](https://github.com/hashicorp/setup-terraform)

## 🔐 Security Best Practices

**State File Security:**
```hcl
# backend.tf - Use remote state with encryption
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-terraform-state"
    storage_account_name = "sttfstate001"
    container_name       = "tfstate"
    key                  = "prod.terraform.tfstate"
    use_azuread_auth     = true  # Use Azure AD auth instead of access keys
  }
}
```

**Secrets Management:**
```hcl
# Never store secrets in code
# ❌ WRONG
variable "database_password" {
  default = "SuperSecret123!"
}

# ✅ CORRECT - Reference from Key Vault
data "azurerm_key_vault_secret" "db_password" {
  name         = "database-password"
  key_vault_id = azurerm_key_vault.main.id
}

resource "azurerm_mssql_server" "main" {
  name                         = "sql-server-001"
  administrator_login          = "sqladmin"
  administrator_login_password = data.azurerm_key_vault_secret.db_password.value
  # ...
}
```

**Principle of Least Privilege:**
```hcl
resource "azurerm_role_assignment" "storage_reader" {
  scope                = azurerm_storage_account.main.id
  role_definition_name = "Storage Blob Data Reader"  # Not "Owner"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}
```

## 📋 .gitignore Template

```gitignore
# .gitignore for Terraform projects

# Local .terraform directories
**/.terraform/*

# .tfstate files
*.tfstate
*.tfstate.*

# Crash log files
crash.log
crash.*.log

# Exclude all .tfvars files, which are likely to contain sensitive data
*.tfvars
*.tfvars.json

# Ignore override files as they are usually used to override resources locally
override.tf
override.tf.json
*_override.tf
*_override.tf.json

# Ignore CLI configuration files
.terraformrc
terraform.rc

# Ignore plan files
*.tfplan

# Ignore lock files if not using lock file versioning
# .terraform.lock.hcl
```
