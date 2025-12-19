---
id: task-37
title: 'Feature: Generate AI Foundry project + enable Bing grounding'
status: To Do
assignee: []
created_date: '2025-12-18 21:45'
labels:
  - feature ai-foundry bing grounding
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Add a first-class way to provision an Azure AI Foundry project and configure it to use Bing Search grounding from this landing zone.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Deployment template(s) can create an AI Foundry project as part of the landing zone (no manual portal steps required for baseline).
- [ ] #2 Bing Search grounding can be enabled/disabled via a clear input parameter and is off by default.
- [ ] #3 Documentation includes a minimal example showing how to deploy with Bing grounding enabled.
- [ ] #4 All IaC validation steps for the modified path pass (e.g., bicep build / terraform validate where applicable).
<!-- AC:END -->
