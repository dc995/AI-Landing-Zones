---
id: task-37.3
title: Add patch toggle for Bing grounding + deploy flag
status: To Do
assignee: []
created_date: '2025-12-19 01:56'
labels:
  - feature
  - ai-foundry
  - bing
  - terraform
  - scripts
dependencies: []
parent_task_id: task-37
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Add a helper script named 'patch' to enable/disable Azure AI Foundry Agents Bing grounding for an existing sandbox deployment, and add a deploy-time flag to enable grounding during initial sandbox deployments (Terraform + inner-loop helpers only; no Bicep changes). Reference: https://learn.microsoft.com/en-us/azure/ai-foundry/agents/how-to/tools/bing-tools?view=foundry&viewFallbackFrom=foundry-classic&tabs=grounding-with-bing&pivots=python
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Provide a PowerShell helper script (named 'patch') that can enable Bing grounding for an existing sandbox deployment using the full set of current sandbox parameters (no manual portal steps).
- [ ] #2 The same helper script can disable (drop) Bing grounding for that existing deployment and returns the system to the pre-grounding state.
- [ ] #3 Sandbox deploy helper supports a flag (e.g., -EnableBingGrounding) that enables grounding on initial deployments, wiring through to Terraform inputs consistently.
- [ ] #4 Operations are safe-by-default (confirmation gate for destructive/changes, clear logs, idempotent re-runs).
- [ ] #5 Documentation updated to describe the new patch flow and deploy flag, including the Microsoft Learn reference link.
<!-- AC:END -->
