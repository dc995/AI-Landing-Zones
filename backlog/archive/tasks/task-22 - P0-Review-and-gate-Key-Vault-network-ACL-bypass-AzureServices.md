---
id: task-22
title: 'P0: Review and gate Key Vault network ACL bypass AzureServices'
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
Make any use of Key Vault network ACL bypass AzureServices explicit, optional, and documented (sandbox-only rationale).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Bypass AzureServices is not enabled implicitly; it requires explicit opt-in
- [ ] #2 Docs explain tradeoffs and recommended production posture
- [ ] #3 Configuration paths are tested/validated for both enabled and disabled modes
<!-- AC:END -->
