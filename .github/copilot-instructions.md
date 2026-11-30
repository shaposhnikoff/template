# Copilot instructions

Repository-wide instructions for GitHub Copilot (chat, code review and the
coding agent). The full agent rules live in [AGENTS.md](../AGENTS.md); this
file summarises the most important ones.

- This is a repository template; changes are mostly Markdown, YAML, JSON,
  shell and Terraform. Write all content in English.
- GitHub Actions: pin actions to full commit SHAs, keep `permissions`
  minimal, use `persist-credentials: false`, and pass untrusted input
  through `env:` rather than `${{ }}` inside `run:`.
- When reviewing pull requests, flag: unpinned actions, `write-all` or missing
  `permissions`, `pull_request_target` with checkout, secrets in code, and
  missing `timeout-minutes`.
- Prefer small, focused changes and Conventional Commit messages.
