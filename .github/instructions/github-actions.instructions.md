---
applyTo: ".github/workflows/**/*.yml,.github/actions/**/action.yml"
---

# GitHub Actions conventions

Path-specific Copilot instructions: applied only to files matching `applyTo`.

- Top-level `permissions: contents: read`; elevate per job.
- Pin `uses:` to a 40-character SHA followed by `# vX.Y.Z`.
- `actions/checkout` must set `persist-credentials: false`.
- Every job sets `timeout-minutes`.
- Use `concurrency` with `cancel-in-progress` for pull request workflows.
- Untrusted values (`github.event.pull_request.title`, `github.head_ref`,
  issue bodies, etc.) go into `env:` and are referenced as `"$VAR"` in shell.
- Workflows that must be required status checks should also run on
  `merge_group` if the merge queue is enabled.
