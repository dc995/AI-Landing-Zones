# GitHub Copilot Instructions

---
description: PowerShell script naming conventions for the scripts directory
applyTo: 'scripts/**/*.ps1'
---

## PowerShell Script Naming

- All PowerShell script filenames placed under the `scripts/` tree must use **PascalCase words separated by hyphens** (e.g., `Deploy-Sandbox.ps1`).
- Avoid lowercase or mixed-case variants (`deploy-sandbox.ps1`, `Deploy-sandbox.ps1`, etc.); rename existing files immediately if the casing drifts.
- When generating new automation, ensure any references in docs, READMEs, or other scripts match the PascalCase filename exactly to prevent case-sensitive CI/CD failures.
