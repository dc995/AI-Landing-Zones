---
id: task-25
title: 'P1: Make public IP dependency deterministic for KV ip_rules'
status: To Do
assignee: []
created_date: '2025-12-12 18:58'
labels:
  - reliability
  - security
  - terraform
  - scripts
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reduce reliance on ipify/http detection for bootstrap; support explicit input and handle environments without a stable public IP.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Scripts support explicit runner/deployer IP CIDR input without calling external “what is my IP” services
- [ ] #2 If no IP is provided/detectable, scripts fail with actionable guidance or use a documented safe fallback
- [ ] #3 Terraform variable wiring remains type-safe (list of CIDRs)
<!-- AC:END -->
