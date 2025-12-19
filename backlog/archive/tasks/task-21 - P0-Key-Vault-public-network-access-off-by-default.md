---
id: task-21
title: 'P0: Key Vault public network access off by default'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - security
  - governance
  - terraform
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Change Key Vault posture so public network access is disabled by default, with an explicit sandbox/testing opt-in and documented guardrails.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Default configuration disables Key Vault public network access
- [ ] #2 Sandbox/testing can opt-in explicitly with clear variable/flag naming
- [ ] #3 Documentation explains when/why public access is allowed and required safeguards
<!-- AC:END -->
