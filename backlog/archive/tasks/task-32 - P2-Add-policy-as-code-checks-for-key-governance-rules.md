---
id: task-32
title: 'P2: Add policy-as-code checks for key governance rules'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - governance
  - ci
  - terraform
  - security
dependencies: []
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Introduce policy checks (regions, public access defaults, diagnostics) and integrate into CI for continuous enforcement.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Policy rules cover at least: region allowlist, Key Vault public access defaults, and required diagnostics
- [ ] #2 CI runs policy checks on PRs/branches
- [ ] #3 Documentation explains how to run policy checks locally
<!-- AC:END -->
