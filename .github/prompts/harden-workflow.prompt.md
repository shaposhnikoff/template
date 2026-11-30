---
description: Review and harden a GitHub Actions workflow
mode: agent
---

# Harden a workflow

Review the workflow file I point you to and make it follow
[.github/instructions/github-actions.instructions.md](../instructions/github-actions.instructions.md):

1. Add minimal `permissions` at workflow and job level.
2. Pin every action to a commit SHA with a version comment.
3. Add `persist-credentials: false` to every checkout.
4. Move any `${{ github.event.* }}` used in `run:` into `env:`.
5. Add `timeout-minutes` and `concurrency`.
6. Explain each change in a short list after the diff.
