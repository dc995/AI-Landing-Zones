---
id: task-37.2
title: Enable Bing grounding (Bing Search + wiring + docs)
status: To Do
assignee: []
created_date: '2025-12-18 21:45'
labels:
  - bing grounding docs security
dependencies: []
parent_task_id: task-37
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Add Bing Search grounding enablement: provision required Bing Search resource(s) if needed and wire the resulting endpoint/keys into the AI Foundry project/tooling path used by this landing zone.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Bing Search resource (or required Azure component) is provisioned or referenced via a parameterized option.
- [ ] #2 The Foundry project (or its connections/config) is configured to use Bing grounding when enabled.
- [ ] #3 Secrets/keys are handled according to the repo guidance (avoid persisting secrets in state when possible; use Key Vault or Azure-managed patterns).
- [ ] #4 Docs/examples show how to enable Bing grounding and how to validate it.
<!-- AC:END -->
