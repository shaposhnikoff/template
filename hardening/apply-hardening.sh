#!/usr/bin/env bash
# Applies the security baseline from docs/security-hardening.md to a repository
# using the GitHub CLI. Idempotent: safe to re-run.
#
# The script adapts to the target repository instead of copying this
# template's settings blindly:
#   * features the plan does not include (e.g. secret scanning on a private
#     repo without GitHub Secret Protection) are skipped with a warning;
#   * required status checks are taken from the checks that actually run on
#     the target's default branch (or from --checks);
#   * the CodeQL merge gate is added only if the repo has CodeQL results;
#   * SHA pinning is required only if every action in the target's workflows
#     is already pinned, and the allow-list includes the actions it uses.
#
# Usage:
#   ./hardening/apply-hardening.sh OWNER/REPO [options]
#
# Options:
#   --apply              Make changes (default is a dry run).
#   --checks "a,b,c"     Required status check names (job names). Overrides
#                        auto-detection. Use --checks "" to require none.
#   --approvals N        Required approving reviews (default: 1).
#   --no-signed-commits  Do not require signed commits on the default branch.
#   --no-rulesets        Skip rulesets.
#   --codeql-default     Enable CodeQL default setup (extended query suite),
#                        wait up to 5 min for the first analysis, then add the
#                        code scanning merge gate. Skipped if the repository
#                        already runs CodeQL from a workflow (advanced setup).
#
# Requirements: gh (authenticated with admin rights on the repo), jq.

set -euo pipefail

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 2; }

REPO="${1:-}"
[[ -z "${REPO}" || "${REPO}" != */* ]] && usage
shift

DRY_RUN=true
CHECKS_OVERRIDE=""
CHECKS_SET=false
APPROVALS=1
SIGNED_COMMITS=true
RULESETS=true
CODEQL_DEFAULT=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply) DRY_RUN=false ;;
    --checks) CHECKS_OVERRIDE="${2-}"; CHECKS_SET=true; shift ;;
    --approvals) APPROVALS="${2:?}"; shift ;;
    --no-signed-commits) SIGNED_COMMITS=false ;;
    --no-rulesets) RULESETS=false ;;
    --codeql-default) CODEQL_DEFAULT=true ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
  shift
done

for bin in gh jq; do
  command -v "${bin}" >/dev/null || { echo "${bin} is required" >&2; exit 1; }
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULESET_DIR="${SCRIPT_DIR}/../.github/rulesets"
GITHUB_ACTIONS_APP_ID=15368

# Third-party actions used by this template's own workflows.
BASE_PATTERNS=(
  "step-security/harden-runner@*"
  "raven-actions/actionlint@*"
  "DavidAnson/markdownlint-cli2-action@*"
  "zizmorcore/zizmor-action@*"
  "ossf/scorecard-action@*"
  "amannn/action-semantic-pull-request@*"
)

APPLIED=()
SKIPPED=()

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }

# step "description" METHOD PATH [gh api args...]
# Runs a mutating API call. Failures are reported and recorded, not fatal.
step() {
  local desc="$1" method="$2" path="$3"; shift 3
  STEP_OK=false
  if ${DRY_RUN}; then
    info "[dry-run] ${method} ${path}"
    APPLIED+=("${desc} (dry run)")
    return 0
  fi
  local err
  if err="$(gh api -X "${method}" -H "X-GitHub-Api-Version: 2022-11-28" "${path}" "$@" 2>&1 >/dev/null)"; then
    info "ok"
    STEP_OK=true
    APPLIED+=("${desc}")
  else
    warn "skipped: ${err#gh: }"
    SKIPPED+=("${desc}: ${err#gh: }")
  fi
}

# Read-only API call; prints the result, or nothing on error
# (gh prints the error body to stdout, so it must be discarded explicitly).
get() {
  local out
  if out="$(gh api -H "X-GitHub-Api-Version: 2022-11-28" "$@" 2>/dev/null)"; then
    printf '%s' "${out}"
  fi
}

# --- Inspect the target repository ------------------------------------------
repo_json="$(gh api "repos/${REPO}")"
visibility="$(jq -r .visibility <<<"${repo_json}")"
default_branch="$(jq -r .default_branch <<<"${repo_json}")"
owner_type="$(jq -r .owner.type <<<"${repo_json}")"
log "Repository ${REPO}: ${visibility}, owner ${owner_type}, default branch ${default_branch}; dry run: ${DRY_RUN}"

# Third-party actions referenced by the target's workflows
workflow_files="$(get "repos/${REPO}/contents/.github/workflows" --jq '.[] | select(.type=="file") | select(.name|test("\\.ya?ml$")) | .path')"
uses_refs=""
for wf in ${workflow_files}; do
  content="$(get -H "Accept: application/vnd.github.raw" "repos/${REPO}/contents/${wf}")"
  uses_refs+="$(grep -oE "uses:[[:space:]]*['\"]?[A-Za-z0-9_.-]+/[^[:space:]'\"#]+" <<<"${content}" \
    | sed -E "s/uses:[[:space:]]*['\"]?//" || true)"$'\n'
done
uses_refs="$(grep -vE '^(\./|docker://|$)' <<<"${uses_refs}" | sort -u || true)"

unpinned="$(grep -vE '@[0-9a-f]{40}$' <<<"${uses_refs}" || true)"
target_patterns=()
while IFS= read -r ref; do
  [[ -z "${ref}" ]] && continue
  action="${ref%@*}"
  case "${action}" in actions/*|github/*) continue ;; esac   # GitHub-owned
  target_patterns+=("${action}@*")
done <<<"${uses_refs}"

# Required-check candidates: GitHub Actions check runs on the head commit of
# the most recent pull request (= checks that really run on PRs). Push-only,
# scheduled and housekeeping jobs are excluded.
EXCLUDED_CHECKS='^(Dependabot|label|stale|copilot-setup-steps|Scorecard analysis|security-report)$'
detected_checks=""
check_source="none"
last_pr="$(get "repos/${REPO}/pulls?state=all&sort=created&direction=desc&per_page=1" --jq '.[0] | "\(.number) \(.head.sha)"')"
if [[ -n "${last_pr}" && "${last_pr}" != "null null" ]]; then
  pr_sha="${last_pr#* }"
  check_source="PR #${last_pr%% *}"
  detected_checks="$(get "repos/${REPO}/commits/${pr_sha}/check-runs?per_page=100" \
    --jq ".check_runs[] | select(.app.id == ${GITHUB_ACTIONS_APP_ID}) | .name" \
    | grep -vE "${EXCLUDED_CHECKS}" | sort -u || true)"
fi

# CodeQL results present?
codeql_results="$(get "repos/${REPO}/code-scanning/analyses?tool_name=CodeQL&per_page=1" --jq 'length')"
[[ "${codeql_results}" =~ ^[1-9] ]] && has_codeql=true || has_codeql=false

info "workflows: $(wc -w <<<"${workflow_files}" | tr -d ' '), third-party actions: ${#target_patterns[@]}, unpinned refs: $(grep -c . <<<"${unpinned}" || true)"
info "checks on ${check_source}: $(tr '\n' ' ' <<<"${detected_checks:-<none>}")"
info "CodeQL results: ${has_codeql}"

# --- 1. Merge settings -------------------------------------------------------
log "Merge settings: squash only, auto-delete branches, auto-merge"
step "merge settings" PATCH "repos/${REPO}" \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -F delete_branch_on_merge=true -F allow_auto_merge=true -F allow_update_branch=true \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY

# --- 2. Secret scanning ------------------------------------------------------
# Public repos: free. Private repos: need GitHub Secret Protection (paid,
# organisation-owned repos). Each feature is set separately so one missing
# feature doesn't block the others.
log "Secret scanning"
for feature in secret_scanning secret_scanning_push_protection secret_scanning_non_provider_patterns; do
  step "${feature}" PATCH "repos/${REPO}" --input - <<JSON
{ "security_and_analysis": { "${feature}": { "status": "enabled" } } }
JSON
done

# --- 3. Dependabot -----------------------------------------------------------
log "Dependabot alerts and security updates"
step "Dependabot alerts" PUT "repos/${REPO}/vulnerability-alerts"
step "Dependabot security updates" PUT "repos/${REPO}/automated-security-fixes"

# --- 4. CodeQL default setup (optional) -------------------------------------
if ${CODEQL_DEFAULT}; then
  log "CodeQL default setup (query suite: extended)"
  if grep -q '^github/codeql-action/analyze@' <<<"${uses_refs}"; then
    warn "skipped: a workflow already runs CodeQL (advanced setup); default setup would reject its results"
    SKIPPED+=("CodeQL default setup: advanced setup workflow present")
  else
    current="$(get "repos/${REPO}/code-scanning/default-setup" --jq .state)"
    info "current state: ${current:-unknown}"
    if [[ "${current}" == "configured" ]]; then
      info "already configured"
      APPLIED+=("CodeQL default setup (already configured)")
    else
      step "CodeQL default setup" PATCH "repos/${REPO}/code-scanning/default-setup" \
        -f state=configured -f query_suite=extended
      if ${STEP_OK} && ! ${has_codeql}; then
        printf '    waiting for the first CodeQL analysis'
        for _ in $(seq 1 15); do
          sleep 20
          printf '.'
          n="$(get "repos/${REPO}/code-scanning/analyses?tool_name=CodeQL&per_page=1" --jq 'length')"
          if [[ "${n}" =~ ^[1-9] ]]; then has_codeql=true; break; fi
        done
        echo
        if ${has_codeql}; then
          info "first analysis is in: the code scanning merge gate will be added"
        else
          warn "no analysis yet: re-run the script later to add the code scanning merge gate"
        fi
      fi
    fi
  fi
fi

# --- 5. Private vulnerability reporting -------------------------------------
if [[ "${visibility}" == "public" ]]; then
  log "Private vulnerability reporting"
  step "private vulnerability reporting" PUT "repos/${REPO}/private-vulnerability-reporting"
fi

# --- 6. GitHub Actions -------------------------------------------------------
log "Actions: read-only GITHUB_TOKEN, Actions cannot approve PRs"
step "workflow token permissions" PUT "repos/${REPO}/actions/permissions/workflow" \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false

sha_pinning=true
if [[ -n "${unpinned}" ]]; then
  sha_pinning=false
  warn "not requiring SHA pinning: these actions are not pinned to a full SHA:"
  sed 's/^/      /' <<<"${unpinned}"
  SKIPPED+=("SHA pinning: pin the actions above first (e.g. with 'pinact' or 'ratchet'), then re-run")
fi

log "Actions: allow GitHub-owned, verified and listed actions (sha_pinning_required=${sha_pinning})"
step "allowed actions policy" PUT "repos/${REPO}/actions/permissions" \
  -F enabled=true -f allowed_actions=selected -F sha_pinning_required="${sha_pinning}"

patterns_json="$(printf '%s\n' "${BASE_PATTERNS[@]}" ${target_patterns[@]+"${target_patterns[@]}"} \
  | jq -Rn '[inputs | select(length > 0)] | unique')"
info "allow-list: $(jq -r 'join(", ")' <<<"${patterns_json}")"
step "allowed actions list" PUT "repos/${REPO}/actions/permissions/selected-actions" --input - <<JSON
{ "github_owned_allowed": true, "verified_allowed": true, "patterns_allowed": ${patterns_json} }
JSON

if [[ "${visibility}" == "public" ]]; then
  log "Actions: approval required for workflows from first-time contributors"
  step "fork PR approval policy" PUT "repos/${REPO}/actions/permissions/fork-pr-contributor-approval" \
    -f approval_policy=first_time_contributors
fi

# --- 7. Labels ---------------------------------------------------------------
log "Labels"
labels_ok=0
while IFS='|' read -r name color desc; do
  if ${DRY_RUN}; then
    labels_ok=$((labels_ok + 1))
  elif gh label create "${name}" --repo "${REPO}" --color "${color}" --description "${desc}" --force >/dev/null 2>&1; then
    labels_ok=$((labels_ok + 1))
  else
    SKIPPED+=("label ${name}")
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
info "${labels_ok} labels$(${DRY_RUN} && echo ' (dry run)')"
APPLIED+=("labels")

# --- 8. Rulesets -------------------------------------------------------------
if ${RULESETS}; then
  if ${CHECKS_SET}; then
    checks="$(tr ',' '\n' <<<"${CHECKS_OVERRIDE}" | sed 's/^ *//;s/ *$//' | grep . || true)"
  else
    checks="${detected_checks}"
  fi
  checks_json="$(jq -Rnc --argjson app "${GITHUB_ACTIONS_APP_ID}" \
    '[inputs | select(length > 0) | {context: ., integration_id: $app}]' <<<"${checks}")"

  if [[ "${checks_json}" == "[]" ]]; then
    warn "no required status checks (none found on the latest PR); pass --checks to set them"
  else
    info "required checks: $(jq -r 'map(.context) | join(", ")' <<<"${checks_json}")"
    ${CHECKS_SET} || info "(detected from ${check_source}; review this list, override with --checks)"
  fi
  ${has_codeql} || warn "CodeQL results not found (or not readable with this token): code scanning merge gate left out"

  existing="$(get "repos/${REPO}/rulesets" --jq '.[] | "\(.id)\t\(.name)"')"
  for file in "${RULESET_DIR}"/*.json; do
    # Adapt the template ruleset to this repository
    body="$(jq \
      --argjson checks "${checks_json}" \
      --argjson codeql "${has_codeql}" \
      --argjson signed "${SIGNED_COMMITS}" \
      --argjson approvals "${APPROVALS}" '
      .rules |= map(
          if .type == "required_status_checks" then
            (if ($checks | length) == 0 then empty
             else .parameters.required_status_checks = $checks end)
          elif .type == "code_scanning" and ($codeql | not) then empty
          elif .type == "required_signatures" and ($signed | not) then empty
          elif .type == "pull_request" then .parameters.required_approving_review_count = $approvals
          else . end)' "${file}")"
    name="$(jq -r .name <<<"${body}")"
    id="$(awk -F'\t' -v n="${name}" '$2 == n {print $1}' <<<"${existing}")"
    if [[ -n "${id}" ]]; then
      log "Ruleset '${name}': update (id ${id})"
      step "ruleset ${name}" PUT "repos/${REPO}/rulesets/${id}" --input - <<<"${body}"
    else
      log "Ruleset '${name}': create"
      step "ruleset ${name}" POST "repos/${REPO}/rulesets" --input - <<<"${body}"
    fi
  done
fi

# --- Summary -----------------------------------------------------------------
log "Summary"
for a in ${APPLIED[@]+"${APPLIED[@]}"}; do printf '    \033[1;32m✓\033[0m %s\n' "${a}"; done
for s in "${SKIPPED[@]+"${SKIPPED[@]}"}"; do printf '    \033[1;33m✗\033[0m %s\n' "${s}"; done

if [[ "${visibility}" == "private" ]]; then
  cat <<'EOF'

    Private repository notes:
    - Secret scanning, push protection, CodeQL and dependency review need
      GitHub Secret Protection / Code Security, which are available only for
      organisation-owned repositories. Without them, workflows that upload
      SARIF (codeql.yml, zizmor.yml, scorecard.yml) and dependency-review.yml
      will fail; don't copy those workflows, or make the repository public.
    - Rulesets on private repositories need GitHub Pro (personal accounts)
      or GitHub Team (organisations).
    - Free alternative for secrets: run gitleaks or trufflehog in CI.
EOF
fi

cat <<'EOF'

    Not covered by this script:
    - CodeQL: use --codeql-default (default setup) OR a codeql.yml workflow
      (advanced setup), not both.
    - Discussions categories, "Template repository" checkbox.
EOF
