#!/usr/bin/env bash
# Applies the security baseline from docs/security-hardening.md to a repository
# using the GitHub CLI. Idempotent: safe to re-run.
#
# Usage:
#   ./hardening/apply-hardening.sh OWNER/REPO            # dry run (default)
#   ./hardening/apply-hardening.sh OWNER/REPO --apply    # make changes
#
# Requirements: gh (authenticated with admin rights on the repo), jq.
# For organisation-wide rollout prefer Terraform (hardening/terraform) or
# organisation rulesets + security configurations.

set -euo pipefail

REPO="${1:-}"
MODE="${2:---dry-run}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULESET_DIR="${SCRIPT_DIR}/../.github/rulesets"

if [[ -z "${REPO}" || "${REPO}" != */* ]]; then
  echo "Usage: $0 OWNER/REPO [--apply]" >&2
  exit 2
fi
command -v gh >/dev/null || { echo "gh is required" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }

DRY_RUN=true
[[ "${MODE}" == "--apply" ]] && DRY_RUN=false

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
# api METHOD PATH [extra gh api args...]
api() {
  local method="$1" path="$2"; shift 2
  if ${DRY_RUN}; then
    printf '    [dry-run] gh api -X %s %s %s\n' "${method}" "${path}" "$*"
  else
    gh api -X "${method}" -H "X-GitHub-Api-Version: 2022-11-28" "${path}" "$@" >/dev/null
  fi
}

visibility="$(gh api "repos/${REPO}" --jq .visibility)"
log "Repository ${REPO} (${visibility}); dry run: ${DRY_RUN}"

# --- 1. Merge settings -------------------------------------------------------
log "Merge settings: squash only, auto-delete branches, auto-merge"
api PATCH "repos/${REPO}" \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -F delete_branch_on_merge=true -F allow_auto_merge=true -F allow_update_branch=true \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY

# --- 2. Secret scanning + push protection -----------------------------------
# Free for public repos; private repos need GitHub Secret Protection.
log "Secret scanning, push protection, non-provider patterns"
api PATCH "repos/${REPO}" --input - <<'JSON'
{
  "security_and_analysis": {
    "secret_scanning": { "status": "enabled" },
    "secret_scanning_push_protection": { "status": "enabled" },
    "secret_scanning_non_provider_patterns": { "status": "enabled" }
  }
}
JSON

# --- 3. Dependabot -----------------------------------------------------------
log "Dependabot alerts and security updates"
api PUT "repos/${REPO}/vulnerability-alerts"
api PUT "repos/${REPO}/automated-security-fixes"

# --- 4. Private vulnerability reporting -------------------------------------
if [[ "${visibility}" == "public" ]]; then
  log "Private vulnerability reporting"
  api PUT "repos/${REPO}/private-vulnerability-reporting"
fi

# --- 5. GitHub Actions hardening --------------------------------------------
log "Actions: read-only GITHUB_TOKEN, no PR approvals by Actions"
api PUT "repos/${REPO}/actions/permissions/workflow" \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false

log "Actions: allow GitHub-owned, verified and listed actions; require SHA pinning"
api PUT "repos/${REPO}/actions/permissions" \
  -F enabled=true -f allowed_actions=selected -F sha_pinning_required=true
api PUT "repos/${REPO}/actions/permissions/selected-actions" --input - <<'JSON'
{
  "github_owned_allowed": true,
  "verified_allowed": true,
  "patterns_allowed": [
    "step-security/harden-runner@*",
    "raven-actions/actionlint@*",
    "DavidAnson/markdownlint-cli2-action@*",
    "zizmorcore/zizmor-action@*",
    "ossf/scorecard-action@*",
    "amannn/action-semantic-pull-request@*"
  ]
}
JSON

if [[ "${visibility}" == "public" ]]; then
  log "Actions: require approval for workflows from first-time contributors"
  api PUT "repos/${REPO}/actions/permissions/fork-pr-contributor-approval" \
    -f approval_policy=first_time_contributors
fi

# --- 6. Labels used by issue forms, labeler and release notes ---------------
log "Labels"
while IFS='|' read -r name color desc; do
  if ${DRY_RUN}; then
    printf '    [dry-run] gh label create %s --force\n' "${name}"
  else
    gh label create "${name}" --repo "${REPO}" --color "${color}" --description "${desc}" --force >/dev/null
  fi
done <<'LABELS'
bug|d73a4a|Something is not working
triage|fbca04|Needs triage by a maintainer
enhancement|a2eeef|New feature or request
documentation|0075ca|Documentation changes
accessibility|5319e7|Accessibility barrier or improvement
security|b60205|Security-related change
dependencies|0366d6|Dependency updates
ci|1d76db|CI/CD and repository automation
breaking-change|e11d21|Breaking change
skip-changelog|cccccc|Exclude from release notes
pinned|006b75|Never marked stale
LABELS

# --- 7. Rulesets -------------------------------------------------------------
existing="$(gh api "repos/${REPO}/rulesets" --jq '.[] | "\(.id)\t\(.name)"' 2>/dev/null || true)"
for file in "${RULESET_DIR}"/*.json; do
  name="$(jq -r .name "${file}")"
  id="$(awk -F'\t' -v n="${name}" '$2 == n {print $1}' <<<"${existing}")"
  if [[ -n "${id}" ]]; then
    log "Ruleset '${name}': update (id ${id})"
    api PUT "repos/${REPO}/rulesets/${id}" --input "${file}"
  else
    log "Ruleset '${name}': create"
    api POST "repos/${REPO}/rulesets" --input "${file}"
  fi
done

log "Done. Not covered by this script (do these in the UI or via Terraform):"
cat <<'EOF'
    - CodeQL: either keep .github/workflows/codeql.yml (advanced setup) or
      enable Default setup in Settings → Advanced Security. Not both.
    - Enable Discussions and create the "Ideas" and "Q&A" categories.
    - Tick "Template repository" in Settings → General if this is a template.
EOF
