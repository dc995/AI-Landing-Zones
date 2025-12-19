# AI Landing Zone Sandbox Operations Manual

This manual explains how to set up, operate, and retire sandbox Azure AI Landing Zone (AI LZ) environments using the Terraform configuration and helper scripts contained in this repository. It targets engineers who need a repeatable test lifecycle prior to promoting changes into banking-regulated tiers.

## 1. Scope and Components

- **Terraform root module**: `terraform/` provisions the Azure landing zone using Azure Verified Modules (AVM) and banking guardrails.
- **Sandbox tooling**: `scripts/sandbox-deploy/` provides wrapper scripts for deploying and tearing down sandboxes with unique labels so multiple environments can exist simultaneously.
- **Documentation references**: Banking requirements (`.github/instructions/*.md`), dependency manifest (`terraform/DEPENDENCY-MANIFEST.md`), and this manual.

## 2. Prerequisites

1. **Access**
   - Azure subscription: `<YOUR_SUBSCRIPTION_NAME>` (tenant `<YOUR_TENANT_ID>`).
   - IAM roles: Owner or Contributor plus User Access Administrator to grant role assignments/CMK permissions.
2. **Tooling**
   - Azure CLI (latest) logged in via `az login --use-device-code` if interactive auth is required.
   - Terraform `>= 1.9, < 2.0` on PowerShell 7.
3. **Network**
   - Connectivity from the on-premises Jenkins runner (or workstation) to Azure via VPN/ExpressRoute so private endpoints can be provisioned.
4. **Local repo**
   - Clone repo and checkout branch `terraformbaseline` (or target branch).
   - Ensure `terraform/terraform.tf` backend is configured for your state storage if different from defaults.

## 3. Variable Strategy (Tracking Deployments)

Sandbox runs are distinguished by the `-DeploymentLabel` parameter. The deployment script derives:

| Input | Derived Resource Names | Terraform Workspace | Plan File |
| --- | --- | --- | --- |
| `sandbox01` | `ai-lz-rg-sandbox01`, `ai-lz-vnet-sandbox01` | `sandbox-sandbox01` | `sandbox-sandbox01.tfplan` |

Guidelines:

- Limit labels to alphanumeric and dashes; the script sanitizes other characters.
- Track labels in your runbook or spreadsheet so you can match Azure resources to Terraform workspaces and state.
- Use different address spaces when running simultaneous sandboxes via `-VnetAddressSpace`.

## 4. Deploying a Sandbox Environment

1. **Confirm Azure context**

   ```powershell
   az account show --output table
   az account set --subscription "<YOUR_SUBSCRIPTION_NAME>"
   ```

2. **Run deployment helper**

   ```powershell
   .\scripts\sandbox-deploy\Deploy-Sandbox.ps1 -DeploymentLabel sandbox01
   ```
   - Optional flags:
     - `-AutoApprove` to apply immediately after planning.
     - `-VnetAddressSpace 192.168.10.0/23` to avoid CIDR conflicts.
3. **Script actions**
   - Ensures Azure CLI context, initializes Terraform, and runs `fmt`/`validate`.
   - Creates or selects workspace `sandbox-<label>`.
   - Overrides Terraform variables `resource_group_name`, `vnet_name`, `vnet_address_space`.
   - Generates plan `sandbox-<label>.tfplan`.
4. **Review & apply**
   - Examine plan output for CMK relaxations, Bastion subnet, and diagnostics settings required by sandbox policy.
   - Apply via `terraform apply sandbox-<label>.tfplan` (or Accept auto-apply output).
5. **Post-deploy validation**
   - Confirm resources in Azure portal/resource graph under the derived resource group.
   - Validate private DNS resolution from on-prem runners.
   - Run the deployment audit generator before any jump/bastion access to capture the deployed state:

       ```powershell
      pwsh -NoLogo -File .\scripts\sandbox-deploy\Generate-DeploymentAudit.ps1 `
             -ResourceGroupName ai-lz-rg-<label> `
             -OutputPath docs/deployment-audit-<label>.md
       ```

       Store the markdown file with the sandbox evidence bundle.
   - Capture evidence: plan JSON (`terraform show -json`), apply logs, state snapshot, and store with the on-premises Jenkins artifacts.

## 5. Operating Tasks

- **Bastion / Jump Access**: Deploy Azure Bastion or jump VM within `snet-bastion` for operator access; restrict NSG rules to approved IP ranges.
- **Experimentation Subnet**: Use `snet-sandbox-tools` for temporary workloads; enforce cleanup after tests.
- **Diagnostics & Monitoring**: Ensure diagnostic settings stream to the CMK-enabled storage account even when CMK is optional in sandbox.
- **Change Iterations**: Edit Terraform as needed, rerun the deployment script with the same label to update the sandbox, and review plan diffs before applying.
- **Multiple Sandboxes**: Run the script with unique labels (e.g., `sandbox02`, `pilot-a`) to stand up concurrent environments. Each label has an isolated workspace/state file.

### 5.1 Jump VM / Bastion Operations

Use `scripts/sandbox-deploy/Start-JumpVmSession.ps1` for consistent operator access. The script manages the credential secret, Bastion tunnel, and RDP launch sequence.

> **Order of operations**: Only start the jump VM session after completing the deployment audit step above so auditors have a baseline prior to operator access.

1. **First-time secret creation** (automatic):

   ```powershell
   pwsh -NoLogo -File .\scripts\sandbox-deploy\Start-JumpVmSession.ps1 `
       -ResourceGroup ai-lz-rg-sbxus01 `
       -BastionName ai-alz-bastion `
       -VmName ai-alz-jumpvm `
       -KeyVaultName genai-kv-0vms `
       -SecretName jumpvm-local-admin `
       -Username ".\jumpadmin"
   ```
   
   - If the specified secret does not exist, the script generates a 24-character random password, stores it in Key Vault, and prints the username/password pair to stdout.
   - Copy the values directly from the terminal and paste them into the RDP prompt; the script intentionally leaves credential caching off to avoid Windows Hello/domain-controller lookups.
2. **Subsequent logons**:
   
   - Run the same command. The script retrieves the existing secret, prints it again, sets up the Bastion tunnel on port `53389`, and launches `mstsc /v:127.0.0.1:53389`.
   
   - If you prefer cached credentials, append `-UseCredentialCache` (CMDKEY entry is deleted automatically when MSTSC exits).
3. **Secret rotation / manual override**:

   ```powershell
   az keyvault secret set `
     --vault-name genai-kv-0vms `
     --name jumpvm-local-admin `
     --value (New-Guid)
   ```
   
   - Re-run the script to display the new value and ensure operators update their records.
4. **Audit considerations**:
   - Key Vault access policies/logs capture every secret read/write; export them with the evidence bundle when closing a sandbox.
   - Remind operators to clear terminal history (or redact transcripts) because the password is echoed in plain text by design.

## 6. Promotion Checklist (Sandbox → Regulated Tier)

Before migrating configurations validated in sandbox into QA/Prod:

1. Re-enable CMK enforcement for all services.
2. Increase Azure AI Search replicas to at least 2 and review partitions per workload.
3. Remove or lock down Bastion/jump hosts per security approval.
4. Re-run tfsec/checkov/tflint and capture evidence for regulated environments.
5. Update documentation (plan, manifest, runbooks) with any design changes discovered in sandbox.

## 7. Tearing Down a Sandbox

1. **Run undeploy helper**

   ```powershell
   .\scripts\sandbox-deploy\Undeploy-Sandbox.ps1 -DeploymentLabel sandbox01 -AutoApprove
   ```

   - Uses the same label to select workspace `sandbox-<label>`.
   - Supplies identical variable overrides to ensure resource targeting.
   - Runs `terraform destroy`, respecting `-AutoApprove` if provided.
2. **Verification**
   - Confirm resource group deletion in Azure.
   - Remove related logs/evidence or archive them with teardown notes.
3. **Workspace housekeeping**
   - Optional: `terraform workspace delete sandbox-<label>` once state files are no longer needed.

## 8. Troubleshooting Tips

| Symptom | Resolution |
| --- | --- |
| `az account show` fails | Run `az login --use-device-code` or ensure CLI version is up to date. |
| Terraform cannot select workspace | Verify label spelling; deploy script must run at least once to create workspace. |
| Address space overlap | Pass a different `-VnetAddressSpace` when deploying the conflicting sandbox. |
| Destroy stuck on dependent resources | Check for manual changes in Azure (locks, policy). Remove manual artifacts or import them into state before re-running destroy. |

## 9. Record Keeping

Maintain a simple ledger for each sandbox run:

| Deployment Label | Workspace | RG Name | VNet CIDR | Owner | Created | Destroyed |
| --- | --- | --- | --- | --- | --- | --- |
| sandbox01 | `sandbox-sandbox01` | `ai-lz-rg-sandbox01` | `192.168.0.0/23` | alice@contoso | 2025-11-24 | Pending |

Storing this alongside evidence bundles ensures auditors can track environment lifecycle from creation through teardown.

---
Use this manual as the authoritative process for AI LZ sandbox lifecycles. Update it whenever Terraform variables, scripts, or compliance guardrails change so the procedure stays aligned with banking requirements.
