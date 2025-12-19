---
id: task-27
title: 'P1: Add sandbox preflight validator script'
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
Create a preflight validation step for az login/subscription, provider registration, RBAC, Key Vault reachability, and Bastion/Jump prerequisites.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Preflight can be run standalone and produces clear pass/fail output
- [ ] #2 Deploy/undeploy scripts call preflight (or document when to run it)
- [ ] #3 Common failure modes have actionable remediation guidance
<!-- AC:END -->
