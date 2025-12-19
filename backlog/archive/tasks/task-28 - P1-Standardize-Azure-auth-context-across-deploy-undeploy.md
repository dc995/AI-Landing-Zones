---
id: task-28
title: 'P1: Standardize Azure auth context across deploy/undeploy'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - reliability
  - scripts
  - dx
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Ensure all sandbox scripts consistently set/validate Azure authentication context to avoid relying on implicit caller state.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Deploy and undeploy scripts validate subscription/tenant context before running terraform
- [ ] #2 Scripts fail fast with clear guidance when az login/account context is missing
- [ ] #3 Behavior is consistent across fresh shells
<!-- AC:END -->
