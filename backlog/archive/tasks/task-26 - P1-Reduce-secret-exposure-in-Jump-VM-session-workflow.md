---
id: task-26
title: 'P1: Reduce secret exposure in Jump VM session workflow'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - security
  - scripts
  - operations
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Adjust Jump VM session helper to avoid printing secrets by default and reduce accidental disclosure during sessions.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Secret values are not echoed to console by default
- [ ] #2 An explicit opt-in mode exists for displaying/copying the secret when needed
- [ ] #3 Docs updated with safe handling guidance
<!-- AC:END -->
