---
id: task-19
title: 'P0: Remove committed Terraform artifacts'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - security
  - terraform
  - repo-hygiene
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Remove committed Terraform artifacts (state/plan/workspaces) from source control and harden ignore rules to prevent reintroduction.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Repository does not contain Terraform state/plan artifacts (e.g., *.tfstate, *.tfstate.backup, *.tfplan, terraform.tfstate.d, .terraform/) in tracked files
- [ ] #2 Root .gitignore reliably ignores Terraform state/plan/workspace artifacts for this repo layout
- [ ] #3 Docs updated to state that Terraform state must never be committed
<!-- AC:END -->
