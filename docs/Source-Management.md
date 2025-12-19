# Source management (Git workflow)

This repo is typically worked using a **fork + upstream** model:

- **upstream**: the canonical repo (here: `Azure/AI-Landing-Zones`)
- **origin**: your fork (here: `dc995/AI-Landing-Zones`)

That lets you:
- pull updates from `upstream`
- push your work to `origin`
- open PRs from `origin/<branch>` into `upstream/main`

## 1) Recommended remote setup

One-time setup (from your local clone):

```bash
# origin = your fork
git remote set-url origin https://github.com/dc995/AI-Landing-Zones.git

# upstream = canonical repo
git remote add upstream https://github.com/Azure/AI-Landing-Zones.git
# (or if it already exists)
# git remote set-url upstream https://github.com/Azure/AI-Landing-Zones.git

git remote -v
```

## 2) Day-to-day workflow using a feature branch (example: `regulatedindustry`)

### A. Create your feature branch off upstream/main

This avoids accidentally branching from an outdated `main`.

```bash
# Get latest upstream state
git fetch upstream

# Create a fresh local main from upstream/main
git switch main
git reset --hard upstream/main

# Create and switch to your feature branch
git switch -c regulatedindustry
```

### B. Do work locally (commit early, commit often)

```bash
git status

# Stage and commit
git add -A
git commit -m "<your message>"
```

### C. Push your feature branch to your fork (origin)

```bash
git push -u origin regulatedindustry
```

From here you open a PR:
- base repo: `Azure/AI-Landing-Zones`
- base branch: `main`
- compare: `dc995:regulatedindustry`

## 3) Keeping your feature branch up to date with upstream

Choose one of the two patterns below.

### Option 1: Rebase (linear history)

```bash
git fetch upstream

git switch regulatedindustry

git rebase upstream/main
# resolve conflicts if needed

git push --force-with-lease
```

### Option 2: Merge (preserves merges)

```bash
git fetch upstream

git switch regulatedindustry

git merge upstream/main

git push
```

## 4) Keeping your fork’s `main` aligned with upstream/main

You typically want `origin/main` to track `upstream/main` closely.

```bash
git fetch upstream

git switch main
git reset --hard upstream/main

git push origin main --force-with-lease
```

Notes:
- `--force-with-lease` is safer than `--force` (it refuses to overwrite if the remote moved unexpectedly).
- If other people commit directly to your fork’s `main`, avoid force pushing.

## 5) “Push only upstream state to my fork (no local changes)”

If your goal is to make your fork match the current upstream state *without pushing your local feature work*:

```bash
# Fetch upstream and push that exact ref to your fork's main

git fetch upstream main

git push origin upstream/main:main
# If you need to overwrite fork main to match upstream exactly:
# git push origin upstream/main:main --force-with-lease
```

## 6) Hygiene: avoid committing local-only artifacts

When working with Terraform and azd, keep local runtime artifacts out of Git:
- `.terraform/`
- `*.tfstate*`
- `*.tfplan`
- `*.plan`
- azd environment files under `.azure/` (often contain local state/secrets)

Use `.gitignore` to enforce this repo-wide.

## 7) Quick commands cheat-sheet

```bash
# What branch am I on?
git branch --show-current

# What changed?
git status

# What remotes do I have?
git remote -v

# Update local view of upstream/origin
git fetch --all --prune

# Push current branch to origin
# (first push adds -u to set upstream tracking)
git push -u origin HEAD
```
