# AGENTS.md

Instructions for AI coding agents (GitHub Copilot coding agent, Claude Code,
Codex, Cursor and others that read this file). Humans: see
[CONTRIBUTING.md](.github/CONTRIBUTING.md).

## Project overview

A GitHub repository template: community health files, issue/PR templates,
hardened CI workflows and a repository security hardening kit.
There is no application code; most files are Markdown, YAML, JSON, shell and
Terraform.

## Commands

```bash
actionlint                     # lint workflows
yamllint --strict .            # lint YAML
npx markdownlint-cli2 "**/*.md" # lint Markdown
zizmor .github/workflows       # security audit of workflows
```

Run all of them before proposing a change.

## Rules

- Pin every third-party action to a full 40-character commit SHA with a
  `# vX.Y.Z` comment. Never use `@main` or a bare tag.
- Every workflow sets `permissions: contents: read` at the top level; jobs
  request additional scopes explicitly.
- Always pass `persist-credentials: false` to `actions/checkout`.
- Never interpolate `${{ github.event.* }}` directly into `run:`; pass it via
  `env:` instead.
- Never use `pull_request_target` together with a checkout of the PR head.
- Do not commit secrets, tokens, internal hostnames or customer names.
- Keep documentation in English.
- Follow [ACCESSIBILITY.md](.github/ACCESSIBILITY.md) for anything user-facing.

## Boundaries

- Do not change `.github/rulesets/`, `CODEOWNERS` or `SECURITY.md` without an
  explicit request in the issue.
- Do not modify `LICENSE`.
