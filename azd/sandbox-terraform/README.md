# Sandbox Terraform with azd

This folder provides an optional [Azure Developer CLI (azd)](https://learn.microsoft.com/azure/developer/azure-developer-cli/overview) entry point so you can stand up and tear down the sandbox landing zone with `azd up` / `azd down` while reusing the existing Terraform root in `terraform/`.

## Prerequisites

- `azd` CLI v1.9.0 or newer
- Azure CLI signed in to the sandbox subscription (`ME-MngEnv981556-davidcra-1`)
- Terraform 1.6+ is automatically managed by `azd`

## How it works

- `infra.provider` is set to `terraform`, so `azd up` orchestrates `terraform init`, `plan`, and `apply` for you.
- The Terraform workspace name automatically matches the azd environment (for example, `azd env new sandboxtest` creates/uses the `sandboxtest` workspace).
- Any `azd env set <key> <value>` call becomes available to Terraform as `TF_VAR_<key>` (e.g., `resource_group_name`).
- This template reuses the existing `terraform/` directory; no Terraform files are duplicated.

## Quick start

```powershell
cd azd/sandbox-terraform
azd env new sandboxtest --subscription ME-MngEnv981556-davidcra-1 --location swedencentral

# Provide Terraform variables via azd env (automatically exported as TF_VAR_*)
azd env set location swedencentral
# Ensure sandbox resources are easy to identify
azd env set resource_group_name ai-lz-rg-sbx01
azd env set vnet_name ai-lz-vnet-sbx01
azd env set vnet_address_space 192.168.10.0/23

# Optional: disable telemetry for test runs
azd env set enable_telemetry false

# Provision
azd up

# Tear down when finished
azd down --purge
```

### Notes

- Keep sandbox naming consistent (e.g., prefix everything with `sbx` or `sandboxtest`) so that the Azure portal clearly identifies test assets.
- Because Terraform stores state per workspace, running `azd env refresh` before `azd down` ensures your local environment stays aligned with the remote state.
- `azd down --purge` destroys the deployment and removes the corresponding remote state blob; omit `--purge` if you want to keep the state for later re-use.

## Customization ideas

- Create additional azd environments (e.g., `azd env new sandboxtest02`) to parallelize experiments.
- Check the generated plan with `azd infra plan` before approving changes if you need manual review.
- Add pre/post hooks (see `azure.yaml`) for sandbox-specific smoke tests or evidence collection.
