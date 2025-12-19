# AI Landing Zone + Banking Requirements Merge Plan

## 1. Purpose
- Describe how the existing Azure AI Landing Zone reference implementation will incorporate the stricter banking requirements captured in the Terraform banking PRD.
- Identify gaps, optional deltas, and operating considerations when the solution is executed by on-premises Jenkins pipelines.

## 2. Baseline Alignment
| Area | Existing Landing Zone | Banking Expectation | Action |
| --- | --- | --- | --- |
| Network Topology | Hub-spoke VNet, private endpoints optional | Hub-spoke with **mandatory** `snet-privateendpoints`, NSG flow logs, conditional forwarders | Update docs to mark these as required controls; Terraform to enforce subnet + NSG creation.
| Identity & Encryption | Key Vault CMK optional depending on workload | CMK enforced for Key Vault, Storage, OpenAI, AI Search | Apply single-root-module dependency chain (Key Vault PE → DNS → CMK → assignments) before data-plane deployment.
| Core Services | AI Foundry, Azure OpenAI, Storage, Monitor | Same services but locked to private endpoints, resource locks, diagnostic settings | Keep architecture intact; tighten defaults to banking posture.

## 3. Banking-Specific Enhancements
1. **Azure AI Search (Standard tier)**
   - Required dependency for Azure AI Foundry Agents.
   - CMK enforcement, private endpoint, `privatelink.search.windows.net`, diagnostic streaming, management locks.
   - Replica defaults: `dev=1`, `qa/prod=2`; partitions scale as vectors grow.
2. **Terraform Execution Model**
   - Single root module with explicit `depends_on`, no nested modules.
   - On-premises Jenkins pipeline orchestrates fmt/validate/tfsec/checkov → plan → approval → apply with evidence stored under `pipelines/` artifacts.
3. **Tagging & Evidence**
   - `compliance=banking-regulated`, `managed_by=terraform`, environment tags.
   - Capture plan/apply/state JSON and attach to Jenkins build output.
4. **Service Scope Guardrail**
   - Only AI Foundry Agents + dependencies (AI Search, OpenAI, Key Vault, Storage, monitoring) until bank approves more services.

## 4. Gap Analysis
| Gap | Description | Plan |
| --- | --- | --- |
| Execution References | Legacy docs mention generic automation | Update documentation to reference the on-premises Jenkins automation and point to `pipelines/` directory (completed). |
| Service Footprint | Default landing zone suggests optional services | Add new scope callout in docs/readme clarifying banking footprint and approval workflow.
| Replica/SLA Defaults | Not defined in Terraform | Introduce variables/locals for environment-based replica counts when Terraform work begins.
| Pipeline Samples | None exist | Build Jenkins pipeline sample(s) under `pipelines/` following banking validation steps.

## 5. Operating & Performance Considerations
- **Performance**: Dev may run AI Search with a single replica (lower throughput) while QA/Prod mirror original performance through ≥2 replicas and partition scaling triggers (<15 GB/partition).
- **Operations**: The on-premises Jenkins platform is the authoritative runner. Runbooks must cover DNS validation (nslookup via on-prem runner), CMK status checks, and artifact retention for audits.
- **Change Control**: Any additional Azure service must pass banking security review before being added to Terraform; document approval process in repository wiki/docs.

## 5a. Sandbox Deployment Option

- **Purpose**: Enable experimentation, validation, and early testing without invoking full banking compliance overhead.
- **Key Differences**:
  - CMK enforcement is optional for Sandbox; resources may rely on platform-managed keys while still keeping private endpoints enabled.
  - Introduce an Azure Bastion instance (or jump VM) inside a dedicated `snet-bastion` subnet to allow secure operator access for troubleshooting.
  - Expand the VNet address space (e.g., reserve `/24` experimentation subnet) so teams can temporarily deploy auxiliary services/tools.
- **Guardrails**:
  - Sandbox stays isolated in a separate subscription or resource group; no production data is stored.
  - Diagnostic settings, tagging, and Terraform evidence capture remain in place to ease promotion to regulated environments.
  - A migration checklist documents deltas (e.g., enable CMK, remove Bastion, tighten NSGs) before moving workloads into QA/Prod.

## 6. Next Actions
1. Update README/docs with a "Banking Mode" section referencing this plan and the instruction files.
2. Parameterize Terraform (when coding starts) with environment-aware defaults (replica counts, CMK toggles, tagging) and ensure zero public exposure for all services.
3. Populate `pipelines/` with Jenkinsfile templates that execute fmt/validate/tfsec/checkov, generate plan artifacts, and upload evidence to storage.
4. Review with security/architecture stakeholders to confirm no additional controls (e.g., Azure Firewall, DDoS Standard) are required before implementing Terraform changes.
