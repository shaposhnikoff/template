# Contributing

Thanks for taking the time to contribute! GitHub links to this file when
someone opens an issue or pull request.

## Ways to contribute

- Report bugs with the **Bug report** issue form.
- Suggest features with the **Feature request** form.
- Report accessibility barriers with the **Accessibility barrier** form.
- Ask questions in [Discussions](../../discussions), not in issues.
- Report security problems privately, see [SECURITY.md](SECURITY.md).

## Development setup

The quickest way is a GitHub Codespace or a local Dev Container:
the configuration is in [`.devcontainer/`](../.devcontainer/devcontainer.json).

## Workflow

1. Fork the repository and create a branch from `main`:
   `git switch -c feat/short-description`.
2. Make your change. Keep pull requests small and focused.
3. Run the checks locally:

   ```bash
   actionlint
   yamllint .
   npx markdownlint-cli2 "**/*.md"
   ```

4. Commit using [Conventional Commits](https://www.conventionalcommits.org/)
   (`feat:`, `fix:`, `docs:`, `ci:`, `chore:`).
5. Open a pull request and fill in the template.

## Review

- Code owners (see [`CODEOWNERS`](CODEOWNERS)) are requested automatically.
- All CI checks must pass before merge.
- We squash-merge; the PR title becomes the commit message.

## Accessibility

Changes that affect user-facing output must follow the expectations in
[ACCESSIBILITY.md](ACCESSIBILITY.md).

## AI-assisted contributions

AI-assisted contributions are welcome. You are responsible for every line you
submit: review it, test it, and mention AI assistance in the PR description.
