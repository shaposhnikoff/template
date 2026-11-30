# Repository hardening kit

Tools to apply and monitor the security baseline described in
[docs/security-hardening.md](../docs/security-hardening.md) on any GitHub
repository.

| Tool | What it does | When to use |
| --- | --- | --- |
| [`apply-hardening.sh`](apply-hardening.sh) | Applies the baseline to one repository through the GitHub CLI, adapting it to what that repository already has | One-off hardening of a repo, quick fixes |
| [`terraform/`](terraform) | The same baseline as code for many repositories | Ongoing, reviewable management of several repos |
| [`security-report.sh`](security-report.sh) | Builds a report (tables + Mermaid charts, or CSV) of open code scanning, Dependabot and secret scanning alerts | Weekly review, personal accounts without Security overview |

## Contents

- [Quick start](#quick-start)
- [Prerequisites](#prerequisites)
- [apply-hardening.sh](#apply-hardeningsh)
  - [Usage and options](#usage-and-options)
  - [What it changes](#what-it-changes)
  - [How it adapts to the target repository](#how-it-adapts-to-the-target-repository)
  - [Reading the output](#reading-the-output)
  - [Examples](#examples)
  - [After applying: working with the protected branch](#after-applying-working-with-the-protected-branch)
  - [Rollback](#rollback)
- [security-report.sh](#security-reportsh)
- [Terraform](#terraform)
- [Plan and visibility limitations](#plan-and-visibility-limitations)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)

## Quick start

```bash
gh auth login                                   # once
./hardening/apply-hardening.sh OWNER/REPO       # dry run: prints the plan, changes nothing
./hardening/apply-hardening.sh OWNER/REPO --apply
./hardening/security-report.sh OWNER/REPO       # Markdown report on stdout
```

> **Always run the dry run first and read it.** Rulesets take effect
> immediately: a wrong required check blocks every pull request, and required
> SHA pinning stops workflows that reference actions by tag.

## Prerequisites

| Requirement | Notes |
| --- | --- |
| Bash 4.4+ | macOS ships Bash 3.2; install a newer one (`brew install bash`). The scripts use `#!/usr/bin/env bash`. |
| [GitHub CLI](https://cli.github.com/) `gh` 2.40+ | Authenticated: `gh auth status` |
| `jq` 1.6+ | `brew install jq` / `apt install jq` |
| Admin role on the target repository | Required for settings, rulesets and security features |

### Token permissions

The default `gh auth login` token (classic scopes `repo`, `workflow`,
`read:org`) is enough for repositories you own.

With a **fine-grained personal access token**, grant on the target
repositories:

| Permission | Access | Used for |
| --- | --- | --- |
| Administration | Read and write | Merge settings, security features, Actions policy, rulesets, private vulnerability reporting |
| Code scanning alerts | Read and write | Detecting CodeQL results, enabling CodeQL default setup |
| Dependabot alerts | Read | Dependabot section of the report |
| Secret scanning alerts | Read | Secret scanning section of the report |
| Contents | Read | Reading workflow files |
| Pull requests, Checks | Read | Detecting required status checks |
| Issues | Read and write | Creating labels |
| Metadata | Read | Always required |

## apply-hardening.sh

### Usage and options

```text
./hardening/apply-hardening.sh OWNER/REPO [options]
```

| Option | Default | Description |
| --- | --- | --- |
| *(none)* | dry run | Inspects the repository and prints every change it would make |
| `--apply` | off | Actually makes the changes |
| `--checks "a,b,c"` | auto-detect | Required status checks (job names). `--checks ""` requires none |
| `--approvals N` | `1` | Required approving reviews on the default branch |
| `--no-signed-commits` | signed required | Do not require verified signatures on the default branch |
| `--no-rulesets` | rulesets on | Skip rulesets; apply only repository settings |
| `--codeql-default` | off | Enable CodeQL default setup (extended queries), wait for the first analysis, then add the CodeQL merge gate |
| `-h`, `--help` | | Show usage |

The script is **idempotent**: re-running it converges the repository to the
same state. Existing rulesets are matched **by name** and updated in place,
so re-running also repairs a ruleset that was applied with wrong values.

A failing API call does not stop the script: the step is marked as skipped
with the reason, and all results are listed in the summary at the end. The
exit code is `0` unless the repository cannot be read at all or the
arguments are invalid.

### What it changes

| # | Area | Setting | API |
| --- | --- | --- | --- |
| 1 | Merge settings | Squash merge only (title = PR title, body = PR body); auto-delete head branches; allow auto-merge; suggest updating branches | `PATCH /repos/{repo}` |
| 2 | Secret scanning | Secret scanning, push protection, non-provider patterns (each set separately) | `PATCH /repos/{repo}` `security_and_analysis` |
| 3 | Dependabot | Dependabot alerts; Dependabot security updates | `PUT /repos/{repo}/vulnerability-alerts`, `PUT .../automated-security-fixes` |
| 4 | CodeQL *(with `--codeql-default`)* | Default setup, `extended` query suite | `PATCH /repos/{repo}/code-scanning/default-setup` |
| 5 | Vulnerability reporting *(public repos)* | Private vulnerability reporting | `PUT /repos/{repo}/private-vulnerability-reporting` |
| 6 | Actions | `GITHUB_TOKEN` read-only by default; Actions cannot approve PRs | `PUT /repos/{repo}/actions/permissions/workflow` |
| 6 | Actions | Allowed actions: GitHub-owned, verified creators and an allow-list; SHA pinning required *(if safe, see below)* | `PUT .../actions/permissions`, `PUT .../actions/permissions/selected-actions` |
| 6 | Actions *(public repos)* | Approval required for workflows from first-time contributors | `PUT .../actions/permissions/fork-pr-contributor-approval` |
| 7 | Labels | `bug`, `triage`, `enhancement`, `documentation`, `accessibility`, `security`, `dependencies`, `ci`, `breaking-change`, `skip-changelog`, `pinned` (created or updated) | `gh label create --force` |
| 8 | Rulesets | `main-branch-protection` and `release-tags-protection`, built from [`.github/rulesets/*.json`](../.github/rulesets) | `POST`/`PUT /repos/{repo}/rulesets` |

#### Rulesets in detail

**`main-branch-protection`**, target: the default branch (`~DEFAULT_BRANCH`)

| Rule | Value |
| --- | --- |
| Restrict deletions | on |
| Block force pushes | on |
| Require linear history | on |
| Require signed commits | on (`--no-signed-commits` to remove) |
| Require a pull request | on |
| Required approvals | `1` (`--approvals N`) |
| Dismiss stale approvals on push | on |
| Require review from code owners | on (no effect if the repo has no `CODEOWNERS`) |
| Require approval of the most recent push | on |
| Require conversation resolution | on |
| Allowed merge methods | squash |
| Required status checks | detected or `--checks`; must be up to date with the base branch; must come from GitHub Actions (app id `15368`) |
| Code scanning gate | CodeQL; blocks on security alerts `high_or_higher` and on alerts of severity `error` *(only if CodeQL results exist)* |
| Bypass | `Admin` role, **pull requests only** |

**`release-tags-protection`**, target: tags `refs/tags/v*`: no deletion, no
update, no force push. Creating new tags is still allowed.

### How it adapts to the target repository

Before changing anything, the script reads the repository:

| It reads | To decide |
| --- | --- |
| Visibility, owner type, default branch | Which features to try (e.g. private vulnerability reporting only on public repos) |
| All `uses:` in `.github/workflows/*.yml` | Whether SHA pinning can be required, and which third-party actions to add to the allow-list |
| GitHub Actions check runs on the **latest pull request** | Required status checks |
| CodeQL analyses | Whether to add the code scanning gate |
| Existing rulesets | Whether to create or update |

Decision rules:

- **Required status checks** are the GitHub Actions check runs on the head
  commit of the most recent PR, excluding housekeeping jobs (`Dependabot`,
  `label`, `stale`, `copilot-setup-steps`, `Scorecard analysis`,
  `security-report`). Checks that only run on push or on a schedule are
  never required, because they would never report on a PR.
  If the repository has no PRs yet, **no** checks are required; pass
  `--checks`.
- **SHA pinning** is required only if **every** referenced action and
  reusable workflow is pinned to a 40-character SHA. Otherwise the unpinned
  references are printed and pinning is left off. Pin them, for example
  with [`pinact`](https://github.com/suzuki-shunsuke/pinact) or
  [`ratchet`](https://github.com/sethvargo/ratchet), then re-run.
- **Allow-list** = the actions used by this template's own workflows plus
  every third-party action the target already uses, so existing workflows
  keep running. GitHub-owned (`actions/*`, `github/*`) and verified-creator
  actions are always allowed.
- **CodeQL gate** is added only when CodeQL results exist (already, or after
  `--codeql-default` finished its first analysis within 5 minutes).
  `--codeql-default` is skipped if a workflow already calls
  `github/codeql-action/analyze` (advanced setup); GitHub does not accept
  advanced-setup results while default setup is enabled.

### Reading the output

```text
==> Repository OWNER/REPO: public, owner User, default branch main; dry run: true
    workflows: 3, third-party actions: 2, unpinned refs: 4
    checks on PR #12: build lint test
    CodeQL results: false
==> Merge settings: squash only, auto-delete branches, auto-merge
    [dry-run] PATCH repos/OWNER/REPO
...
==> Actions: allow GitHub-owned, verified and listed actions (sha_pinning_required=false)
  ! not requiring SHA pinning: these actions are not pinned to a full SHA:
      actions/checkout@v4
      actions/setup-go@v5
...
    required checks: build, lint, test
    (detected from PR #12; review this list, override with --checks)
  ! CodeQL results not found (or not readable with this token): code scanning merge gate left out
==> Ruleset 'main-branch-protection': create
==> Summary
    ✓ merge settings
    ✗ secret_scanning: Secret scanning is not available for this repository. (HTTP 422)
```

| Marker | Meaning |
| --- | --- |
| `==>` | Step |
| `[dry-run]` | Call that would be made with `--apply` |
| `!` (yellow) | Something was left out or skipped, with the reason |
| `✓` / `✗` | Summary: applied / skipped (with the API error) |

### Examples

```bash
# Plan for one repository
./hardening/apply-hardening.sh shaposhnikoff/wsprbeacon

# Apply, enable CodeQL without a workflow, add the CodeQL gate
./hardening/apply-hardening.sh shaposhnikoff/wsprbeacon --apply --codeql-default

# Set required checks explicitly (use the target repo's job names)
./hardening/apply-hardening.sh OWNER/REPO --apply --checks "build,test,lint"

# Solo project: no review required, unsigned commits allowed
./hardening/apply-hardening.sh OWNER/REPO --apply --approvals 0 --no-signed-commits

# Settings only, no rulesets (e.g. private repo on a Free plan)
./hardening/apply-hardening.sh OWNER/REPO --apply --no-rulesets

# Dry run for every public, non-archived repository you own
gh repo list OWNER --visibility public --no-archived --limit 200 \
  --json nameWithOwner --jq '.[].nameWithOwner' |
while read -r repo; do
  ./hardening/apply-hardening.sh "$repo" > "plan-${repo//\//_}.txt" 2>&1
done
```

### After applying: working with the protected branch

- **No direct pushes to the default branch.** Work on a branch and open a PR:

  ```bash
  git switch -c fix/something
  git push -u origin fix/something
  gh pr create --fill
  gh pr merge --squash --auto      # merges once checks pass
  ```

- **Solo maintainer:** with `--approvals 1` nobody else can approve your PR.
  The `Admin` bypass (pull requests only) lets you merge anyway: on the PR
  page, tick *Merge without waiting for requirements to be met (bypass
  rules)*. Or apply with `--approvals 0`.
- **Signed commits:** squash merges made on github.com are signed by GitHub,
  so the PR flow works without local signing. Locally signed commits are only
  needed if you merge from the command line in a way that pushes your own
  commits to the default branch. To set up SSH signing:

  ```bash
  git config --global gpg.format ssh
  git config --global user.signingkey ~/.ssh/id_ed25519.pub
  git config --global commit.gpgsign true
  gh ssh-key add ~/.ssh/id_ed25519.pub --type signing
  ```

- **Release tags** `v*` cannot be moved or deleted. Create a new version
  instead of re-tagging.
- **New workflows** must pin actions by SHA if pinning was enabled, and use
  allowed actions only; otherwise they fail to start with a policy error.

### Rollback

Every change can be reverted with the GitHub CLI (or in Settings).

```bash
REPO=OWNER/REPO

# List rulesets, then disable (keeps the definition) or delete one
gh api "repos/$REPO/rulesets" --jq '.[] | "\(.id)\t\(.name)\t\(.enforcement)"'
gh api -X PUT "repos/$REPO/rulesets/ID" -f enforcement=disabled
gh api -X DELETE "repos/$REPO/rulesets/ID"

# Actions: allow all actions, no SHA pinning
gh api -X PUT "repos/$REPO/actions/permissions" -F enabled=true -f allowed_actions=all -F sha_pinning_required=false

# Actions: read/write GITHUB_TOKEN by default (not recommended)
gh api -X PUT "repos/$REPO/actions/permissions/workflow" -f default_workflow_permissions=write

# Merge settings: re-enable merge commits and rebase merges
gh api -X PATCH "repos/$REPO" -F allow_merge_commit=true -F allow_rebase_merge=true

# CodeQL default setup off
gh api -X PATCH "repos/$REPO/code-scanning/default-setup" -f state=not-configured
```

## security-report.sh

Generates a Markdown report (or CSV) of **open** security alerts. Useful
because charts and trends (Security overview) exist only for organisations.

```text
./hardening/security-report.sh OWNER/REPO [OWNER/REPO...] [options]
```

| Option | Default | Description |
| --- | --- | --- |
| `--format md\|csv` | `md` | Markdown report, or one CSV row per alert |
| `--out DIR` | | Also save raw alert JSON per repository |
| `--from-dir DIR` | | Render from JSON saved with `--out` (no API calls) |
| `--top N` | `15` | Rows in "top rules" and "open alerts" tables |

The Markdown report contains, per repository:

- summary of open alerts per source;
- code scanning: tables by severity, by tool (CodeQL, zizmor, Scorecard…),
  top rules, most severe open alerts with links, a **Mermaid pie chart** by
  severity and an **8-week trend** (`xychart-beta`: bars = opened, line =
  fixed);
- Dependabot: open alerts with package, ecosystem, advisory and manifest;
- secret scanning: open alerts by secret type.

Mermaid blocks render on GitHub (issues, PRs, Markdown files, Job Summaries).

**Tokens:** code scanning needs `security-events: read`, which
`GITHUB_TOKEN` can have. Dependabot and secret scanning alerts **cannot**
be read with `GITHUB_TOKEN`; provide a fine-grained PAT (see
[Token permissions](#token-permissions)). Sections the token cannot read show
"not available".

```bash
# Several repositories into one Markdown file
./hardening/security-report.sh shaposhnikoff/template shaposhnikoff/wsprbeacon > report.md

# CSV for a spreadsheet
./hardening/security-report.sh OWNER/REPO --format csv > alerts.csv

# Fetch once, render twice
./hardening/security-report.sh OWNER/REPO --out data > report.md
./hardening/security-report.sh OWNER/REPO --from-dir data --format csv > alerts.csv
```

**In CI:** [`.github/workflows/security-report.yml`](../.github/workflows/security-report.yml)
runs every Monday (and on demand), writes the report to the run's **Job
Summary** and uploads Markdown, CSV and raw JSON as an artifact kept for 90
days. Add a repository secret `SECURITY_REPORT_TOKEN` (fine-grained PAT) to
include Dependabot and secret scanning.

## Terraform

[`terraform/`](terraform) manages the same baseline declaratively with the
[`integrations/github`](https://registry.terraform.io/providers/integrations/github/latest)
provider (`~> 6.13`, Terraform `>= 1.7`). Existing repositories are
**imported**, not created.

```bash
cd hardening/terraform
cp terraform.tfvars.example terraform.tfvars   # edit
export GITHUB_TOKEN="$(gh auth token)"
terraform init
terraform plan        # review carefully on the first run
terraform apply
```

| Variable | Description |
| --- | --- |
| `owner` | User or organisation |
| `repositories` | Map of repository name → options below |
| `allowed_action_patterns` | Third-party actions allowed in every repository |
| `labels` | Labels to manage |

Per-repository options:

| Option | Default | Meaning |
| --- | --- | --- |
| `required_checks` | `[]` | Job names that run on every PR **in that repository**; empty = no required checks |
| `required_approvals` | `1` | Approving reviews |
| `require_signed_commits` | `true` | Verified signatures on the default branch |
| `require_codeql` | `false` | CodeQL merge gate; only if the repo already has CodeQL results |
| `require_sha_pinning` | `false` | Only if all actions in the repo are pinned by SHA |
| `extra_allowed_actions` | `[]` | Third-party actions this repo uses, e.g. `golangci/golangci-lint-action@*` |

Differences from the script:

- **No auto-detection.** Terraform does not inspect workflows or check runs;
  set `required_checks`, `require_codeql` and `require_sha_pinning` per
  repository yourself (run `apply-hardening.sh` in dry-run mode to see what
  it would detect).
- **Not managed:** private vulnerability reporting, fork PR approval policy
  and CodeQL default setup. Use the script or the UI.
- `github_repository` has `prevent_destroy` and ignores description,
  homepage, topics, visibility, template and Pages, so Terraform never
  deletes a repository or rewrites its metadata.
- `github_issue_labels` manages the **full** label set: labels not in
  `var.labels` are removed from the repository. Add your existing labels to
  the variable first, or switch to per-label `github_issue_label` resources.

The configuration was written against the provider's v6.13 documentation;
run `terraform validate` and review the plan before the first apply.

## Plan and visibility limitations

| Feature | Public repo | Private, personal account | Private, organisation |
| --- | --- | --- | --- |
| Rulesets | free | GitHub Pro | GitHub Team |
| Secret scanning, push protection | free | not available | GitHub Secret Protection |
| CodeQL / code scanning, dependency review | free | not available | GitHub Code Security |
| Private vulnerability reporting | free | not available | not available |
| Dependabot alerts and updates | free | free | free |
| Actions policy, SHA pinning, token permissions | free | free | free |
| Merge settings, labels | free | free | free |

The script tries each feature and reports what the plan does not include,
so it is safe to run on private repositories; expect several `✗` lines.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Secret scanning is not available for this repository (HTTP 422)` | Private repo without GitHub Secret Protection | Expected; skipped. Use `gitleaks`/`trufflehog` in CI instead |
| `Upgrade to GitHub Pro or make this repository public (HTTP 403)` on rulesets | Private repo on a Free plan | Use `--no-rulesets`, upgrade, or make the repo public |
| `Resource not accessible by personal access token (HTTP 403)` | Token lacks a permission | See [Token permissions](#token-permissions) |
| Every PR shows "Expected — Waiting for status to be reported" | A required check never runs on PRs (wrong name, path filter, push-only trigger) | Re-run with the correct `--checks`, or remove `paths:` filters from that workflow |
| PRs blocked by "Code scanning results required" | CodeQL gate enabled, but no CodeQL analysis for the commit | Make sure CodeQL runs on `pull_request`, or re-run without results so the gate is left out |
| Workflow fails to start: "…must be pinned to a full-length commit SHA" | SHA pinning required, workflow uses tags | Pin the action, or turn pinning off (see [Rollback](#rollback)) |
| Workflow fails: "…is not allowed to be used in this repository" | Action not in the allow-list | Re-run the script (it adds actions already used), or add a pattern in Settings → Actions |
| `push declined due to repository rule violations` | Direct push to the protected branch | Use a branch and a PR |
| "Commits must have verified signatures" | Unsigned commits pushed to the default branch | Merge via the PR UI (squash), set up signing, or `--no-signed-commits` |
| Default setup enabled, but `Analyze (…)` from a workflow fails | Both default and advanced CodeQL setup active | Keep one: disable default setup or delete `codeql.yml` |
| Script stops right at the start | Repository not readable: wrong name or not authenticated | `gh auth status`, check `OWNER/REPO` |

## FAQ

**Can I run it on a repository that already has rulesets?**
Yes. Rulesets with the same names are updated; others are left untouched.
Several active rulesets combine (the strictest rule wins), so review
existing ones in Settings → Rules.

**Does it touch my workflows or code?**
No. It changes only repository settings, labels and rulesets. It reads
workflow files to decide on SHA pinning and the allow-list.

**Why are checks detected from the latest PR and not from `main`?**
Checks on `main` include push-only and scheduled jobs that never run on
pull requests; requiring them would block every PR.

**How do I apply it to a whole organisation?**
For many repositories use Terraform, or better, organisation-level
rulesets and security configurations; see
[Rolling out to many repositories](../docs/security-hardening.md#11-rolling-out-to-many-repositories).
