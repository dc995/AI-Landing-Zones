---
id: task-23
title: 'P0: Single source of truth for US region allowlist'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - governance
  - terraform
  - scripts
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Eliminate duplication by consolidating the US-only region allowlist so Terraform and PowerShell automation use the same canonical list.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Region allowlist is defined once and consumed by both Terraform inputs and sandbox scripts
- [ ] #2 Attempting to deploy to a non-allowed region fails fast with a clear error message
- [ ] #3 Docs reflect the canonical allowlist location and update process
<!-- AC:END -->
