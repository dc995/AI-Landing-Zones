# Sandbox Deployment Helper

This folder isolates the tooling required to deploy the Terraform landing zone into the **sandbox** compliance mode so it can be deleted once testing completes.

## Prerequisites

1. **Azure CLI** logged into the tenant `<YOUR_TENANT_ID>`.
2. **Terraform 1.9.x** and PowerShell 7+ available on the Horizon Team Jenkins runner (or your workstation).
3. Network path from the runner to Azure Private Link endpoints (VPN/ExpressRoute) so private-only resources can be created.
4. Acceptance of sandbox guardrails:
   - Customer-managed keys (CMK) may remain disabled, but **private endpoints, diagnostics, and tagging stay enabled**.
   - Deploy Azure Bastion (or a hardened jump VM) inside `snet-bastion` for interactive troubleshooting and keep its NSG scoped to operator IP ranges.
   - Reserve an experimentation subnet (for example `snet-sandbox-tools`) for temporary workloads, and tear them down after validation.
   - Before promoting artifacts to QA/Prod you must re-enable CMK, scale Search replicas to at least 2, remove Bastion unless security-approved, and rerun security evidence collection.

## Usage

1. Open a PowerShell 7 terminal at the repository root.
2. (Optional) Verify you are logged in and targeting the sandbox subscription:
   ```powershell
   az account show --output table
   az account set --subscription "<YOUR_SUBSCRIPTION_NAME>"
   ```
3. Run the helper script:
   ```powershell
   .\scripts\sandbox-deploy\Deploy-Sandbox.ps1 -DeploymentLabel sandbox01
   ```
   - The script automatically:
       - Confirms/sets the Azure subscription (`<YOUR_SUBSCRIPTION_NAME>`).
     - Creates/selects a Terraform workspace named `sandbox-<label>` so multiple sandboxes can coexist.
     - Runs `terraform init`, `fmt -check`, and `validate` inside `terraform/`.
     - Applies per-deployment variable overrides (`resource_group_name`, `vnet_name`, `vnet_address_space`).
     - Creates a plan file named `sandbox-<label>.tfplan`.
    - Add `-AutoApprove` to have the script run `terraform apply -auto-approve sandbox-<label>.tfplan` immediately after planning.
       - When running interactively, you must type the deployment label to confirm (safety guard).
       - In non-interactive/CI mode, the script proceeds without the extra prompt to avoid hanging.
   - Override the address space if needed: `-VnetAddressSpace 192.168.10.0/23`.
4. Review the plan output for sandbox expectations (no public endpoints, CMK relaxed only for sandbox, diagnostics enabled).
5. Apply the plan (manually or via `-AutoApprove`).
6. Capture evidence (plan JSON, apply logs, state snapshot) and store it with the Horizon Team Jenkins artifacts for audit.

## Undeploy / Cleanup

Each deployment label has a dedicated Terraform workspace. Use the same label when tearing down resources:

```powershell
# Example: remove sandbox01 deployment
.\scripts\sandbox-deploy\Undeploy-Sandbox.ps1 -DeploymentLabel sandbox01 -AutoApprove
```

When running interactively with `-AutoApprove`, the script prompts you to type the deployment label before it runs `terraform destroy -auto-approve`.

The undeploy script:

- Initializes Terraform
- Selects the `sandbox-<label>` workspace
- Supplies the same variable overrides used during deployment
- Runs `terraform destroy` (respecting `-AutoApprove` if provided)

Once all sandboxes are removed you can delete the entire `scripts/sandbox-deploy` directory.
