---
id: task-20
title: 'P0: Make destroy flow deterministic (no init -upgrade)'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - reliability
  - terraform
  - scripts
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Ensure sandbox teardown does not upgrade providers/modules during destroy and aligns behavior between deploy/undeploy scripts.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Undeploy path does not use terraform init -upgrade (or equivalent) during destroy
- [ ] #2 Deploy and undeploy scripts use consistent Terraform init/configuration behavior
- [ ] #3 Teardown is repeatable across runs without introducing provider/module drift
<!-- AC:END -->
