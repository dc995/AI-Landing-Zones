---
id: task-37.1
title: Provision AI Foundry project (IaC)
status: To Do
assignee: []
created_date: '2025-12-18 21:45'
labels:
  - ai-foundry infra bicep
dependencies: []
parent_task_id: task-37
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Implement the IaC changes required to generate/provision an Azure AI Foundry project as part of the landing zone deployment flow.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A new/updated IaC entrypoint provisions an AI Foundry project resource with naming aligned to the existing sandbox label conventions.
- [ ] #2 Project creation supports private networking patterns already used in the repo (no unexpected public exposure by default).
- [ ] #3 Example parameters are added/updated to show how to turn this on.
- [ ] #4 Bicep build (and/or terraform validate for the relevant path) passes.
<!-- AC:END -->
