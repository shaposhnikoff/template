# Repository security hardening

A practical baseline for protecting GitHub repositories: branch and tag
protection, CI pipelines that gate merges, and code, secret and dependency
scanning. Everything here is implemented in this repository and can be
applied to others with [`hardening/apply-hardening.sh`](../hardening/apply-hardening.sh)
or [`hardening/terraform`](../hardening/terraform).

## Contents

1. [Threat model in one paragraph](#1-threat-model-in-one-paragraph)
2. [Branch and tag protection with rulesets](#2-branch-and-tag-protection-with-rulesets)
3. [Merge settings](#3-merge-settings)
4. [Required pipelines](#4-required-pipelines)
5. [Code scanning](#5-code-scanning)
6. [Secret scanning and push protection](#6-secret-scanning-and-push-protection)
7. [Dependencies and the supply chain](#7-dependencies-and-the-supply-chain)
8. [GitHub Actions hardening](#8-github-actions-hardening)
9. [Access control](#9-access-control)
10. [Vulnerability disclosure](#10-vulnerability-disclosure)
11. [Rolling out to many repositories](#11-rolling-out-to-many-repositories)
12. [Checklist](#12-checklist)

## 1. Threat model in one paragraph

The realistic risks for most repositories are: a compromised or careless
account pushing directly to `main`; force-pushes that rewrite history; secrets
committed to code; vulnerable or malicious dependencies (including GitHub
Actions themselves); workflows that let untrusted pull requests run code with
a write token; and release tags being moved to point at different code. Each
section below closes one of these doors.

## 2. Branch and tag protection with rulesets

Use **rulesets** (Settings → Rules → Rulesets), not classic branch protection
rules. Rulesets can be layered, have an "Evaluate" dry-run mode (organisations),
show bypass history, can target tags, and can be defined once at organisation
level.

The ready-to-import JSON is in [`.github/rulesets/`](../.github/rulesets):
Settings → Rules → Rulesets → **New ruleset → Import a ruleset**.

### `main-branch-protection` (default branch)

| Rule | Why |
| --- | --- |
| Restrict deletions | `main` cannot be deleted |
| Block force pushes | History cannot be rewritten |
| Require linear history | Easy to audit and revert; pairs with squash merge |
| Require signed commits | Commits are tied to a verified identity. Squash merges made in the GitHub UI are signed by GitHub automatically |
| Require a pull request | No direct pushes |
| 1 approval, code owner review | A second pair of eyes; owners of sensitive paths must approve |
| Dismiss stale approvals | New commits after approval need a fresh review |
| Require approval of the most recent push | The last pusher cannot approve their own changes |
| Require conversation resolution | Review comments cannot be ignored |
| Allowed merge method: squash | One commit per PR on `main` |
| Required status checks (strict) | CI must pass on a branch that is up to date with `main` |
| Checks must come from GitHub Actions (`integration_id: 15368`) | Prevents anyone with a token from faking a green status |
| Code scanning: CodeQL, block on high+ security alerts | New high/critical findings block the merge |

**Bypass:** the `Admin` repository role may bypass *only on pull requests*
(`bypass_mode: pull_request`). This lets a solo maintainer merge their own PR
without a second reviewer, while still forbidding direct pushes. In a team,
remove the bypass entirely.

### `release-tags-protection` (`refs/tags/v*`)

Release tags cannot be deleted, moved or force-updated. Consumers who pin
`@v1.2.3` always get the same code. Tag creation stays allowed.

### Tips

- Status check names in a ruleset must match the **job `name:`** exactly
  (for matrix jobs, the expanded name, e.g. `Analyze (actions)`).
- A check that is required but never runs (path filters, wrong trigger)
  blocks every PR. Do not put `paths:` filters on required workflows; filter
  inside the job instead.
- If you enable the **merge queue**, required workflows must also trigger on
  `merge_group` (already done here).
- Start organisation-wide rulesets in **Evaluate** mode, review "Rule
  insights", then switch to **Active**.

## 3. Merge settings

Settings → General → Pull Requests:

- Allow **squash merging** only; default commit title = PR title.
- **Automatically delete head branches.**
- **Allow auto-merge** (works with required checks; good for Dependabot).
- **Always suggest updating pull request branches.**

## 4. Required pipelines

Workflows in [`.github/workflows/`](../.github/workflows) and which of them
are required checks:

| Workflow | Job / check name | Purpose | Required |
| --- | --- | --- | --- |
| `ci.yml` | `actionlint` | Workflow syntax and shellcheck of `run:` blocks | yes |
| `ci.yml` | `yamllint` | YAML style and errors | yes |
| `ci.yml` | `markdownlint` | Markdown style | yes |
| `zizmor.yml` | `zizmor` | Security audit of workflows | yes |
| `codeql.yml` | `Analyze (actions)` | SAST (CodeQL) | yes |
| `dependency-review.yml` | `dependency-review` | Blocks new vulnerable or badly licensed dependencies | yes |
| `pr-title.yml` | `semantic-title` | Conventional Commit PR titles | yes |
| `scorecard.yml` | — | OpenSSF Scorecard posture report | no (scheduled) |
| `security-report.yml` | — | Weekly alert report with charts | no (scheduled) |
| `labeler.yml`, `stale.yml` | — | Housekeeping | no |

For application repositories add `build` and `test` jobs and require them
too. Keep required check names stable; renaming a job breaks the ruleset.

## 5. Code scanning

**CodeQL** (GitHub's SAST engine) is free for public repositories; private
repositories need GitHub Code Security.

Two ways to enable it. Pick **one**:

| | Default setup | Advanced setup (this repo) |
| --- | --- | --- |
| How | Settings → Advanced Security → CodeQL → Default | `.github/workflows/codeql.yml` |
| Config | None | Languages, query suites, paths, build steps |
| Best for | Most repos, org-wide rollout | Compiled languages with custom builds, custom queries |

Recommendations:

- Use the `security-extended` query suite.
- Include the `actions` language; it finds injection and unsafe-trigger bugs
  in workflows.
- Run on `push` to `main`, on `pull_request`, and weekly on a schedule so new
  queries also scan unchanged code.
- Enable **Copilot Autofix** for code scanning alerts (on by default for
  public repos) to get suggested fixes in PRs.
- Other tools that upload SARIF show up in the same Security tab: here,
  `zizmor` and OpenSSF Scorecard. You can add Trivy, Semgrep, Checkov,
  tfsec, etc.
- Make the result *blocking* with the ruleset `code_scanning` rule, not by
  failing the workflow.
- Charts and trends (Security overview) exist only for organisations and
  enterprises. For personal repositories use
  [`security-report.yml`](../.github/workflows/security-report.yml): a weekly
  Job Summary with alerts by severity, tool and rule, a Mermaid pie chart and
  an 8-week opened-vs-fixed trend, plus CSV/JSON artifacts. Locally:
  `./hardening/security-report.sh OWNER/REPO [OWNER/REPO…] [--format csv]`.

## 6. Secret scanning and push protection

Settings → Advanced Security:

- **Secret scanning**: alerts for committed secrets (whole history).
- **Push protection**: blocks pushes that contain secrets *before* they land.
  This is the single most valuable setting here.
- **Non-provider patterns** and **validity checks**: catch generic secrets
  (private keys, connection strings) and check whether found tokens are
  still live.

Public repositories get all of this for free. Private ones need GitHub Secret
Protection.

Keep [`.github/secret_scanning.yml`](../.github/secret_scanning.yml)
`paths-ignore` minimal. Excluded paths are not scanned at all.

If a secret leaks: **revoke and rotate it first**, then clean up history.
Rewriting history does not un-leak a secret.

## 7. Dependencies and the supply chain

- **Dependabot alerts** and **security updates**: on.
- **Dependabot version updates** ([`.github/dependabot.yml`](../.github/dependabot.yml)):
  include the `github-actions` ecosystem so pinned SHAs get updated. Use
  `groups` to cut PR noise, and `cooldown` so brand-new releases (a common
  vector for compromised packages) wait a few days.
- **Dependency review** on PRs blocks new vulnerable or disallowed-licence
  dependencies.
- **OpenSSF Scorecard** grades the repository on ~20 checks. Aim for 8+.
- For published artefacts: generate **SBOMs** and **build provenance
  attestations** (`actions/attest-build-provenance`), and sign container images.

## 8. GitHub Actions hardening

Repository (or organisation) settings → Actions → General:

| Setting | Value |
| --- | --- |
| Allowed actions | GitHub-owned, verified creators, plus an explicit allow-list |
| Require actions to be pinned to a full-length commit SHA | on |
| Workflow permissions (default `GITHUB_TOKEN`) | **Read repository contents** |
| Allow GitHub Actions to create and approve pull requests | off |
| Fork PR workflows | Require approval for first-time contributors (or all outside collaborators) |

In workflow files (all enforced by `zizmor` and the instructions in
[`AGENTS.md`](../AGENTS.md)):

```yaml
permissions:
  contents: read            # top level: least privilege

jobs:
  build:
    permissions:
      contents: read
      security-events: write   # only what this job needs
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false   # don't leave the token in .git/config

      - name: Safe use of untrusted input
        env:
          PR_TITLE: ${{ github.event.pull_request.title }}
        run: echo "Title: $PR_TITLE"     # never ${{ }} inside run:
```

Rules of thumb:

- **Pin every action to a full SHA** with a version comment. Tags can be
  moved; SHAs cannot. Dependabot keeps them fresh.
- **Never combine `pull_request_target` (or `workflow_run`) with a checkout
  of PR code.** That runs untrusted code with a write token and your
  secrets.
- Prefer **OIDC** (`id-token: write`) over long-lived cloud credentials.
  Scope the cloud-side trust policy to `repo:OWNER/REPO:ref:refs/heads/main`
  or to an environment.
- Put deployment secrets in **environments** with required reviewers and
  branch restrictions, not in repository secrets.
- Consider `step-security/harden-runner` to audit and then block egress from
  runners.
- Self-hosted runners: never on public repositories; use ephemeral runners.

## 9. Access control

- Require **2FA** (organisation setting) and prefer passkeys/security keys.
- Grant access through **teams**, not individuals; use the least role that
  works (Triage/Write/Maintain/Admin).
- Keep the number of **Admins** small; bypass lists in rulesets even smaller.
- Use **fine-grained PATs** or **GitHub Apps** instead of classic PATs;
  set expirations and review them (organisation → Personal access tokens).
- Review **deploy keys**, **webhooks** and installed **GitHub Apps**
  quarterly.
- Stream the **audit log** to your SIEM (organisation/enterprise).

## 10. Vulnerability disclosure

- [`SECURITY.md`](../.github/SECURITY.md) explains how to report and what to
  expect.
- Enable **private vulnerability reporting**; customise the form with
  [`VULNERABILITY_REPORT.yml`](../.github/VULNERABILITY_REPORT.yml).
- Fix in a **temporary private fork** from the draft advisory, then publish
  the advisory and request a CVE from GitHub.

## 11. Rolling out to many repositories

| Scale | Tool |
| --- | --- |
| One repo, quickly | `./hardening/apply-hardening.sh OWNER/REPO` (dry run), then `--apply`; add `--codeql-default` for repos without a CodeQL workflow |
| Many repos, as code | [`hardening/terraform`](../hardening/terraform) with `integrations/github` |
| Whole organisation | **Organisation rulesets** targeting repos by name/property, **security configurations** (Settings → Advanced Security → Configurations) and an org-level `.github` repository for community files and workflow templates |

Custom repository properties (e.g. `tier: critical`) let organisation
rulesets apply stricter rules to some repositories only.

### What the script adapts per repository

Applying another repository's ruleset verbatim is dangerous: required checks
that never run block every pull request, and requiring SHA pinning stops
workflows that use tags. `apply-hardening.sh` therefore:

| Setting | How it is decided |
| --- | --- |
| Required status checks | GitHub Actions check runs on the latest PR, minus housekeeping jobs; override with `--checks "build,test"` |
| CodeQL default setup (`--codeql-default`) | Enabled with the extended query suite unless a workflow already runs CodeQL; the script waits up to 5 minutes for the first analysis |
| CodeQL merge gate | Added only if the repository has CodeQL results (existing, or from `--codeql-default`) |
| SHA pinning required | Only if every `uses:` in the target workflows is pinned to a full SHA; otherwise the unpinned refs are listed (pin them with `pinact` or `ratchet`, then re-run) |
| Actions allow-list | This template's actions plus every third-party action the target already uses |
| Unavailable features | Skipped with a warning and listed in the summary |

Always run the dry run first and read the plan. Re-running updates existing
rulesets by name, so it also repairs a ruleset applied with wrong values.

### Private repositories

| Feature | Public repo | Private, personal account | Private, organisation |
| --- | --- | --- | --- |
| Rulesets / branch protection | free | GitHub Pro | GitHub Team |
| Secret scanning, push protection | free | not available | GitHub Secret Protection |
| CodeQL, code scanning upload (SARIF), dependency review | free | not available | GitHub Code Security |
| Dependabot alerts and updates | free | free | free |
| Actions permissions, SHA pinning | free | free | free |

For private repositories without these licences, do not copy `codeql.yml`,
`zizmor.yml` (SARIF upload), `scorecard.yml` and `dependency-review.yml`:
they will fail. Free substitutes: run `gitleaks` or `trufflehog` for secrets,
and `zizmor` with `advanced-security: false` (findings shown as annotations).

## 12. Checklist

- [ ] Ruleset on default branch: PR, approvals, code owners, signed commits,
      linear history, no force push/delete, required checks from GitHub Actions
- [ ] Ruleset on release tags: no delete/update/force push
- [ ] Squash merge only, auto-delete branches
- [ ] CodeQL (default *or* advanced) + ruleset code scanning gate
- [ ] Secret scanning + push protection + non-provider patterns
- [ ] Dependabot alerts, security updates, version updates for Actions
- [ ] Dependency review on PRs
- [ ] Actions: SHA pinning required, allow-list, read-only `GITHUB_TOKEN`
- [ ] Every workflow: top-level `permissions`, `persist-credentials: false`,
      `timeout-minutes`, no `${{ }}` in `run:`
- [ ] `CODEOWNERS` covers `.github/` and other sensitive paths
- [ ] `SECURITY.md` + private vulnerability reporting
- [ ] OpenSSF Scorecard running; score reviewed
- [ ] 2FA required; teams instead of individuals; tokens reviewed
