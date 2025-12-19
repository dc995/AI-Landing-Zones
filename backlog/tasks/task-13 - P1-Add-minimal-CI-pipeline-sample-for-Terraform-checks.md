---
id: task-13
title: 'P1: Add minimal CI pipeline sample for Terraform checks'
status: To Do
assignee: []
created_date: '2025-12-12 18:57'
labels:
  - ci
  - terraform
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Provide a sample pipeline that runs terraform fmt -check, validate, and plan for the terraform entrypoint.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Pipeline sample exists and is documented in pipelines/README.md
- [ ] #2 Sample runs fmt/validate/plan with safe defaults (no secrets committed)
- [ ] #3 Failure output is actionable (points to fmt/validate issues)
<!-- AC:END -->
