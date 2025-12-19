---
id: task-12
title: 'P1: Decide policy for vendored .terraform/modules in repo'
status: To Do
assignee: []
created_date: '2025-12-12 18:57'
labels:
  - repo-hygiene
  - terraform
  - governance
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Clarify whether vendored .terraform modules are permitted; if not, remove and enforce via ignore rules and CI checks.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Decision documented (allowed vs not allowed) with rationale
- [ ] #2 If not allowed, tracked .terraform module content is removed and blocked from reintroduction
- [ ] #3 CI or repo checks catch accidental commits of .terraform content
<!-- AC:END -->
