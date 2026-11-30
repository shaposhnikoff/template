# GitHub repository template

[![CI](https://github.com/shaposhnikoff/template/actions/workflows/ci.yml/badge.svg)](https://github.com/shaposhnikoff/template/actions/workflows/ci.yml)
[![CodeQL](https://github.com/shaposhnikoff/template/actions/workflows/codeql.yml/badge.svg)](https://github.com/shaposhnikoff/template/actions/workflows/codeql.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/shaposhnikoff/template/badge)](https://scorecard.dev/viewer/?uri=github.com/shaposhnikoff/template)

A reference repository that contains **every file GitHub treats specially**,
each with a working example, plus a **security hardening kit**: rulesets,
required pipelines, code/secret/dependency scanning and scripts to apply it
all to other repositories.

- Repository security best practices: **[docs/security-hardening.md](docs/security-hardening.md)**
- Apply the baseline to a repo: [`hardening/`](hardening) ([full guide](hardening/README.md))
- Security report with tables and charts: [`hardening/security-report.sh`](hardening/security-report.sh)
- Files that only work in other repos (org `.github`, profiles, Pages): [`examples/`](examples)

## Quick start

1. Click **Use this template** (enable it first in Settings → General →
   *Template repository*), or copy the files you need.
2. Replace placeholders: `@shaposhnikoff`, `example.com` e-mail addresses,
   project name in `CITATION.cff` and `LICENSE`.
3. Apply the security baseline:

   ```bash
   ./hardening/apply-hardening.sh OWNER/REPO          # dry run: read the plan
   ./hardening/apply-hardening.sh OWNER/REPO --apply
   ./hardening/apply-hardening.sh OWNER/REPO --apply --checks "build,test"
   ./hardening/apply-hardening.sh OWNER/REPO --apply --codeql-default   # CodeQL without a workflow
   ```

   The script adapts required checks, the CodeQL gate and SHA pinning to the
   target repository and skips features its plan lacks; see
   [what it adapts](docs/security-hardening.md#what-the-script-adapts-per-repository)
   and [private repositories](docs/security-hardening.md#private-repositories).

## File map

**Inherited** = can be placed once in the organisation's `.github` repository
and is then used by every repository that has no copy of its own.
For files allowed in several places, GitHub looks in `.github/`, then the
root, then `docs/`.

### Community health files

| File | What GitHub does with it | Inherited |
| --- | --- | --- |
| [`README.md`](README.md) | Rendered on the repository home page | no |
| [`LICENSE`](LICENSE) | Licence detected and shown in the sidebar | no |
| [`CITATION.cff`](CITATION.cff) | "Cite this repository" button | no |
| [`.github/CONTRIBUTING.md`](.github/CONTRIBUTING.md) | Linked when opening issues and PRs | yes |
| [`.github/CODE_OF_CONDUCT.md`](.github/CODE_OF_CONDUCT.md) | Shown in the sidebar and Community Standards | yes |
| [`.github/SECURITY.md`](.github/SECURITY.md) | Security policy on the Security tab | yes |
| [`.github/SUPPORT.md`](.github/SUPPORT.md) | Linked from the new-issue page | yes |
| [`.github/ACCESSIBILITY.md`](.github/ACCESSIBILITY.md) | Accessibility statement on the repository overview | yes |
| [`.github/GOVERNANCE.md`](.github/GOVERNANCE.md) | Shown in the sidebar | no |
| [`.github/FUNDING.yml`](.github/FUNDING.yml) | "Sponsor" button | yes |
| [`.github/VULNERABILITY_REPORT.yml`](.github/VULNERABILITY_REPORT.yml) | Form for private vulnerability reports | yes |

### Templates

| File | Purpose | Inherited |
| --- | --- | --- |
| [`.github/ISSUE_TEMPLATE/config.yml`](.github/ISSUE_TEMPLATE/config.yml) | Disables blank issues, adds contact links | yes |
| [`.github/ISSUE_TEMPLATE/*.yml`](.github/ISSUE_TEMPLATE) | Issue forms: bug, feature, accessibility barrier | yes |
| [`.github/ISSUE_TEMPLATE/documentation.md`](.github/ISSUE_TEMPLATE/documentation.md) | Classic Markdown issue template | yes |
| [`.github/PULL_REQUEST_TEMPLATE.md`](.github/PULL_REQUEST_TEMPLATE.md) | Pre-fills the PR description | yes |
| [`.github/DISCUSSION_TEMPLATE/*.yml`](.github/DISCUSSION_TEMPLATE) | Forms per Discussions category (file name = category slug) | yes |

Labels referenced by templates must exist in the repository;
`hardening/apply-hardening.sh` creates them.

### Ownership and protection

| File | Purpose |
| --- | --- |
| [`.github/CODEOWNERS`](.github/CODEOWNERS) | Automatic reviewers; mandatory with the ruleset |
| [`.github/rulesets/*.json`](.github/rulesets) | Branch and tag rulesets, importable in Settings → Rules (not read automatically) |

### Automation and security

| File | Purpose |
| --- | --- |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | actionlint, yamllint, markdownlint |
| [`.github/workflows/codeql.yml`](.github/workflows/codeql.yml) | CodeQL code scanning (advanced setup) |
| [`.github/workflows/zizmor.yml`](.github/workflows/zizmor.yml) | Security audit of workflows |
| [`.github/workflows/dependency-review.yml`](.github/workflows/dependency-review.yml) | Blocks vulnerable/badly licensed dependencies in PRs |
| [`.github/workflows/scorecard.yml`](.github/workflows/scorecard.yml) | OpenSSF Scorecard |
| [`.github/workflows/pr-title.yml`](.github/workflows/pr-title.yml) | Conventional Commit PR titles |
| [`.github/workflows/labeler.yml`](.github/workflows/labeler.yml) | Labels PRs by path (safe `pull_request_target` example) |
| [`.github/workflows/stale.yml`](.github/workflows/stale.yml) | Closes inactive issues and PRs |
| [`.github/workflows/security-report.yml`](.github/workflows/security-report.yml) | Weekly security report with tables and Mermaid charts in the Job Summary |
| [`.github/workflows/copilot-setup-steps.yml`](.github/workflows/copilot-setup-steps.yml) | Environment for the Copilot coding agent |
| [`.github/actions/setup-tools/action.yml`](.github/actions/setup-tools/action.yml) | Local composite action (convention, used via `./.github/actions/...`) |
| [`.github/dependabot.yml`](.github/dependabot.yml) | Dependabot version updates |
| [`.github/release.yml`](.github/release.yml) | Categories for generated release notes |
| [`.github/secret_scanning.yml`](.github/secret_scanning.yml) | Paths excluded from secret scanning |
| [`.github/codeql/codeql-config.yml`](.github/codeql/codeql-config.yml) | CodeQL config (convention, referenced by the workflow) |
| [`.github/labeler.yml`](.github/labeler.yml) | Config for `actions/labeler` (convention) |

### Copilot and AI agents

| File | Purpose |
| --- | --- |
| [`AGENTS.md`](AGENTS.md) | Instructions for coding agents (Copilot, Claude Code, Codex…) |
| [`.github/copilot-instructions.md`](.github/copilot-instructions.md) | Repository-wide Copilot instructions |
| [`.github/instructions/*.instructions.md`](.github/instructions) | Path-specific instructions (`applyTo`) |
| [`.github/prompts/*.prompt.md`](.github/prompts) | Reusable prompt files |
| [`.github/agents/*.agent.md`](.github/agents) | Copilot custom agents |

### Code rendering, editor and environment

| File | Purpose |
| --- | --- |
| [`.gitattributes`](.gitattributes) | Line endings and Linguist overrides (`linguist-generated`, `-vendored`, `-documentation`, `-language`) |
| [`.gitignore`](.gitignore) | Ignored files |
| [`.editorconfig`](.editorconfig) | Respected by editors and the GitHub web editor |
| [`.devcontainer/devcontainer.json`](.devcontainer/devcontainer.json) | Codespaces / Dev Containers |
| [`.yamllint.yml`](.yamllint.yml), [`.markdownlint-cli2.yaml`](.markdownlint-cli2.yaml) | Linter configs |

### GitHub Pages

| File | Purpose |
| --- | --- |
| [`docs/_config.yml`](docs/_config.yml) | Jekyll configuration |
| [`docs/index.md`](docs/index.md) | Site home page |
| [`docs/404.html`](docs/404.html) | Custom 404 page |
| [`examples/github-pages/CNAME`](examples/github-pages/CNAME) | Custom domain (example, inactive) |
| [`examples/github-pages/.nojekyll`](examples/github-pages/.nojekyll) | Disable Jekyll (example, inactive) |

## Repository layout

```text
.
├── .devcontainer/         Codespaces
├── .github/
│   ├── ISSUE_TEMPLATE/    issue forms and templates
│   ├── DISCUSSION_TEMPLATE/
│   ├── actions/           local composite actions
│   ├── agents/            Copilot custom agents
│   ├── codeql/            CodeQL config
│   ├── instructions/      path-specific Copilot instructions
│   ├── prompts/           Copilot prompt files
│   ├── rulesets/          importable rulesets (JSON)
│   └── workflows/         GitHub Actions
├── docs/                  GitHub Pages + security hardening guide
├── examples/              files that only work in other repos
└── hardening/             gh-cli script and Terraform to apply the baseline
```

## Licence

[MIT](LICENSE)
