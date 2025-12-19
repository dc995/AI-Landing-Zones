---
id: task-29
title: 'P1: Make PowerShell -> Terraform list var passing robust'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - dx
  - scripts
  - terraform
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Avoid brittle JSON-ish string literals for list variables; use var-files or safe quoting patterns for PowerShell.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 List variables passed from PowerShell arrive in Terraform with correct types (list(string))
- [ ] #2 Scripts handle spaces/quoting safely in PowerShell
- [ ] #3 Docs include recommended invocation patterns
<!-- AC:END -->
