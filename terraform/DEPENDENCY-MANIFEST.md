# Terraform Source Manifest

Last updated: 2025-11-24

This manifest documents every external source that the Terraform configuration under `terraform/` pulls code or providers from so banking compliance teams can verify provenance. All references below are delivered via the Terraform Registry (registry.terraform.io) unless otherwise stated.

## Module Sources

| Block | Purpose | Registry Source | Version Pin | Verification Status | Notes |
| --- | --- | --- | --- | --- | --- |
| `module.naming` | Generates consistent Azure resource names | `Azure/naming/azurerm` | `0.3.0` | **Verified Publisher (Microsoft Azure)** | Published by Azure on the Terraform Registry; no GitHub fetches occur at apply time. |
| `module.test` | Deploys the Azure Verified Module (AVM) AI/ML landing zone reference implementation | `Azure/avm-ptn-aiml-landing-zone/azurerm` | `0.1.1` | **Azure Verified Module** | Module is maintained by Microsoft Azure AVM team; consumes only AzureRM resources and does not download third-party code. |

## Provider Sources

| Provider | Registry Source | Version Constraint | Verification Status | Notes |
| --- | --- | --- | --- | --- |
| `azurerm` | `hashicorp/azurerm` | `~> 4.21` | **HashiCorp Official** | Primary Azure resource provider; signed releases distributed via the Terraform Registry. |
| `http` | `hashicorp/http` | `~> 3.4` | **HashiCorp Official** | Used only for the `data "http" "ip"` data source to discover the invoking IP address during testing. |
| `random` | `hashicorp/random` | `~> 3.5` | **HashiCorp Official** | Currently declared for completeness; not actively used in configuration blocks yet. |

## External Service Calls at Runtime

| Terraform Block | Endpoint | Purpose |
| --- | --- | --- |
| `data "http" "ip"` | `https://api.ipify.org/` | Returns the on-premises Jenkins runner IP so tests can temporarily allow outbound access when public network ACLs are enabled during development. |

## Verification & Change Control Notes

- All modules and providers are pinned to explicit versions to prevent drift.
- Terraform Registry entries listed as "Verified" or "Azure Verified Module" are subject to Microsoft publisher validation before publication.
- No Git submodules, local paths, or GitHub raw downloads are referenced by the current Terraform root module.
- Any future dependency additions must update this manifest before merge to maintain banking transparency requirements.
