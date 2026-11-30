# Examples of files that only work elsewhere

These files are special to GitHub only in a specific repository or location,
so they are inactive here and kept as copy-paste examples.

| Path here | Copy to | Effect |
| --- | --- | --- |
| `org-dot-github/` | root of `ORG/.github` (public) | Default community health files and templates for every repo in the org, public org profile, workflow templates, org-level custom agents |
| `org-dot-github/profile/README.md` | `ORG/.github/profile/README.md` | Public organisation profile page |
| `org-dot-github/workflow-templates/` | `ORG/.github/workflow-templates/` | "Actions → New workflow" starter templates for the org |
| `org-dot-github/agents/` | `ORG/.github/agents/` | Copilot custom agents for every repo in the org |
| `org-dot-github-private/profile/README.md` | `ORG/.github-private/profile/README.md` | Profile visible only to org members |
| `user-profile/README.md` | `USERNAME/USERNAME/README.md` | Personal profile README |
| `github-pages/CNAME` | Pages source folder (e.g. `docs/`) | Custom domain for GitHub Pages |
| `github-pages/.nojekyll` | Pages source folder | Disables Jekyll (needed for folders starting with `_`) |
| `action-repo/action.yml` | root of a repository | Makes the repository an action publishable to Marketplace |

To turn this whole repository into an organisation's `.github` repository,
copy `.github/*.md`, `.github/ISSUE_TEMPLATE/`, `.github/DISCUSSION_TEMPLATE/`,
`.github/PULL_REQUEST_TEMPLATE.md`, `.github/FUNDING.yml` and
`.github/VULNERABILITY_REPORT.yml`, plus the contents of `org-dot-github/`.

Not inherited from the org `.github` repository (must exist in each repo):
`README.md`, `LICENSE`, `CODEOWNERS`, `GOVERNANCE.md`, `CITATION.cff`,
workflows, `dependabot.yml` and Copilot instructions.
