# Diff Report: Public `origin/main` vs Local Workspace

> Scope: compares **public GitHub `origin/main`** to your local workspace at branch `terraformbaseline`, including (1) upstream commits you haven’t pulled and (2) your uncommitted working tree changes + untracked files.

## Executive summary

- **Your branch is behind `origin/main`.** There are upstream changes you don’t have locally.
- **You have local, uncommitted Terraform changes** in 4 tracked files:
  - `terraform/main.tf`
  - `terraform/variables.tf`
  - `terraform/terraform.tf`
  - `terraform/readme.md`
- **You have untracked files/folders (30 items)**, notably Terraform runtime artifacts (`.terraform/`, `*.tfstate`, `*.tfplan`) plus several top-level folders (`.github/`, `azd/`, `backlog/`, `pipelines/`, etc.).

## 1) Upstream changes you are missing (diff: `HEAD..origin/main`)

### `SUPPORT.md`

**What changed**
- Simplifies/normalizes the “How to file issues and get help” text.
- Adds clearer guidance on including correlation IDs and the deployment history link to retrieve them.
- Expands/clarifies “Microsoft Support Policy” and how issues flow between Microsoft support vs GitHub.

**Why it matters**
- Reduces ambiguity for users on where to file issues and what information maintainers/support will need.

**Risk/impact**
- Low. Documentation-only change.

---

### `bicep/infra/main.bicepparam`

**What changed**
- Reorganizes deployment toggles into grouped sections (Observability, Networking, Security, Data, Compute, Governance).
- Changes many defaults from `true` to `false` (e.g., Cosmos DB, Search, Container Registry/Env/Apps, VMs, gateways/firewall/WAF).
- Leaves Key Vault + Storage + monitoring enabled by default, while making most “big” components opt-in.

**Why it matters**
- This materially changes the “default Bicep experience” toward a smaller baseline deployment unless toggles are enabled.

**Risk/impact**
- Medium. Users who relied on previous defaults may see fewer resources deployed without realizing toggles changed.

---

### `bicep/scripts/preprovision.ps1`

**What changed**
- Step 3 (Template Spec creation/publishing) is reworked to be **parallelized**.
- Introduces a max parallel job cap (default `min(processorCount, 10)`) and supports override via `AZURE_PARALLEL_JOBS`.
- Refactors wrapper processing into a job scriptblock that returns structured results (success/failure + action: Found/Reused/Created).

**Why it matters**
- Faster Template Spec build/publish for many wrappers.

**Risk/impact**
- Medium.
  - Parallel `az ts` calls can increase throttling probability.
  - Failures become “per-wrapper”; ensure callers still aggregate and handle failures the way you expect.

---

### `bicep/scripts/preprovision.sh`

**What changed**
- Step 3 is reworked to be **parallelized**.
- Computes a parallelism limit (nproc/sysctl fallback) and caps at 10; supports `AZURE_PARALLEL_JOBS`.
- Implements a background-job model (`process_wrapper` per wrapper) and collects results via temp files.

**Why it matters**
- Same as PowerShell: performance improvements for Template Spec operations.

**Risk/impact**
- Medium.
  - More concurrent Azure CLI calls may trigger throttling.
  - If your environment depends on strictly ordered creation/log output, output becomes inherently less linear.

## 2) Your local uncommitted changes (working tree)

### `terraform/main.tf`

**What changed**
- Adds `locals` to construct Key Vault `ip_rules` from:
  - a static allowlist,
  - `var.key_vault_additional_ip_rules`, and
  - the detected public IP (`data.http.ip`).
- Switches module source from the registry (`Azure/avm-ptn-aiml-landing-zone/azurerm`) to a **local module path** (`./modules/avm-ptn-aiml-landing-zone`).
- Parameterizes previously hardcoded values:
  - `location` → `var.location`
  - `resource_group_name` → `var.resource_group_name`
  - `vnet.name` → `var.vnet_name`
  - `vnet.address_space` → `var.vnet_address_space`
- Adds VM + Bastion tunables (SKU, zoning, encryption-at-host, tunneling).

**Why it matters**
- Better reproducibility for sandbox deployments and fewer “it only works from my IP” Key Vault issues.

**Risk/impact**
- Medium.
  - The local module path must exist and be correct; otherwise `terraform init` will fail.
  - Adding IP rules can be brittle if the static list becomes stale; ensure it’s intentional.

---

### `terraform/variables.tf`

**What changed**
- Adds input variables for sandbox deployment: `resource_group_name`, `location`, `vnet_name`, `vnet_address_space`.
- Adds a **US-only allowlist validation** on `location`.
- Adds `key_vault_additional_ip_rules` for extra allowlisted CIDRs.

**Why it matters**
- Makes the sandbox region governance explicit and prevents accidental non-US deployments.

**Risk/impact**
- Low/medium. Validation can break existing automation if it passes a region not in the allowlist.

---

### `terraform/terraform.tf`

**What changed**
- Bumps Terraform minimum: `>= 1.10, < 2.0`.
- Pins provider versions forward:
  - `azurerm` from `~> 4.21` to `~> 4.54`
  - adds `azapi ~> 2.5`
- Adds an `azapi` provider block.

**Why it matters**
- Aligns with newer provider capabilities and avoids known older-provider gaps.

**Risk/impact**
- Medium. Provider upgrades can change behavior; validate with `terraform plan`.

---

### `terraform/readme.md`

**What changed**
- Updates Terraform minimum version and provider pin references.
- Updates the “Understanding the Terraform Files” section to include `azapi`.

**Why it matters**
- Documentation stays consistent with the configuration.

**Risk/impact**
- Low.

## 3) Untracked/new items (not in Git)

**Summary**
- Untracked items count: **30**.
- Top-level untracked folders include: `.github/`, `azd/`, `backlog/`, `deployments/`, `pipelines/`, `scripts/`, `terrafromdist/`, plus additional files under `docs/`.

**Terraform runtime artifacts (should not be committed)**
- `terraform/.terraform/`
- `terraform/terraform.tfstate`
- `terraform/terraform.tfstate.backup`
- `terraform/terraform.tfstate.d/`
- `terraform/sandbox-sandbox02.tfplan`

**Why it matters**
- These artifacts often contain secrets and are machine-specific. They should remain local (or stored as CI artifacts / remote state), not committed.

## Recommended next steps

1. **Bring your branch up to date** before you turn local changes into commits:
   - Rebase/merge `origin/main` into `terraformbaseline` (your choice of workflow).
2. **Decide what you want to commit**:
   - Your Terraform changes look like intentional sandbox-hardening improvements.
   - Your untracked folders may also be intentional additions; confirm which should be added vs ignored.
3. **Confirm module strategy**:
   - If you keep `source = "./modules/avm-ptn-aiml-landing-zone"`, ensure that folder exists and is tracked appropriately (or switch back to the registry module).
4. **Ensure `.gitignore` covers Terraform artifacts** (`.terraform/`, `*.tfstate*`, `*.tfplan`).

---

### Commands used (for reproducibility)

- Upstream changes: `git diff HEAD..origin/main -- <path>`
- Local changes: `git diff -- <path>`
- Untracked summary: `git status --porcelain`
