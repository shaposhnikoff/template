#!/usr/bin/env bash
# Builds a security report (tables + Mermaid charts) from GitHub code scanning,
# Dependabot and secret scanning alerts.
#
# Usage:
#   ./hardening/security-report.sh OWNER/REPO [OWNER/REPO...] [options]
#
# Options:
#   --format md|csv    Output format (default: md). csv = one row per alert.
#   --out DIR          Also save raw alert JSON per repository to DIR.
#   --from-dir DIR     Render from JSON saved earlier with --out (no API calls).
#   --top N            Rows in "top rules" and "open alerts" tables (default: 15).
#
# Token permissions:
#   code scanning:   security-events: read (GITHUB_TOKEN is enough)
#   Dependabot and secret scanning alerts are NOT readable with GITHUB_TOKEN;
#   provide a fine-grained PAT with "Dependabot alerts: read" and
#   "Secret scanning alerts: read" in GH_TOKEN to include them.
#   Sections the token cannot read are marked "not available".
#
# Requirements: gh, jq.

set -euo pipefail

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 2; }

REPOS=()
FORMAT=md
OUT_DIR=""
FROM_DIR=""
TOP=15
while [[ $# -gt 0 ]]; do
  case "$1" in
    --format) FORMAT="${2:?}"; shift ;;
    --out) OUT_DIR="${2:?}"; shift ;;
    --from-dir) FROM_DIR="${2:?}"; shift ;;
    --top) TOP="${2:?}"; shift ;;
    -h|--help) usage ;;
    -*) echo "Unknown option: $1" >&2; usage ;;
    *) REPOS+=("$1") ;;
  esac
  shift
done
[[ ${#REPOS[@]} -eq 0 ]] && usage
[[ "${FORMAT}" =~ ^(md|csv)$ ]] || usage

command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }
[[ -n "${FROM_DIR}" ]] || command -v gh >/dev/null || { echo "gh is required" >&2; exit 1; }

# fetch REPO KIND -> prints a JSON array, or the string "null" if not readable
fetch() {
  local repo="$1" kind="$2" path out
  if [[ -n "${FROM_DIR}" ]]; then
    local f="${FROM_DIR}/${repo//\//__}.${kind}.json"
    if [[ -f "${f}" ]]; then cat "${f}"; else echo null; fi
    return
  fi
  case "${kind}" in
    code)    path="repos/${repo}/code-scanning/alerts?per_page=100&state=open" ;;
    code_closed) path="repos/${repo}/code-scanning/alerts?per_page=100&state=fixed" ;;
    deps)    path="repos/${repo}/dependabot/alerts?per_page=100&state=open" ;;
    secrets) path="repos/${repo}/secret-scanning/alerts?per_page=100&state=open" ;;
  esac
  if out="$(gh api -H "X-GitHub-Api-Version: 2022-11-28" --paginate "${path}" --jq '.[]' 2>/dev/null)"; then
    jq -s . <<<"${out}"
  else
    echo null
  fi
}

# Normalised severity for code scanning alerts: security severity if present,
# otherwise the rule severity (error/warning/note).
SEV='(.rule.security_severity_level // .rule.severity // "unknown")'
SEV_ORDER='{"critical":0,"high":1,"medium":2,"low":3,"error":4,"warning":5,"note":6,"unknown":7}'

render_md() {
  local repo="$1" code="$2" closed="$3" deps="$4" secrets="$5" now
  now="$(date -u +%Y-%m-%d)"

  echo "## Security report: \`${repo}\`"
  echo
  echo "Generated ${now} (UTC)."
  echo

  # --- Summary ---------------------------------------------------------------
  echo "| Source | Open alerts |"
  echo "| --- | ---: |"
  for pair in "Code scanning|${code}" "Dependabot|${deps}" "Secret scanning|${secrets}"; do
    local label="${pair%%|*}" data="${pair#*|}"
    if [[ "${data}" == "null" ]]; then
      echo "| ${label} | not available |"
    else
      echo "| ${label} | $(jq length <<<"${data}") |"
    fi
  done
  echo

  # --- Code scanning ---------------------------------------------------------
  echo "### Code scanning"
  echo
  if [[ "${code}" == "null" ]]; then
    echo "_Not available: code scanning is not enabled, has no analyses yet, or the token lacks \`security-events: read\`._"
    echo
  elif [[ "$(jq length <<<"${code}")" -eq 0 ]]; then
    echo "No open alerts. :white_check_mark:"
    echo
  else
    echo "#### By severity"
    echo
    echo "| Severity | Open |"
    echo "| --- | ---: |"
    jq -r --argjson ord "${SEV_ORDER}" "group_by(${SEV}) | map({s: (.[0] | ${SEV}), n: length})
      | sort_by(\$ord[.s] // 9) | .[] | \"| \(.s) | \(.n) |\"" <<<"${code}"
    echo
    echo '```mermaid'
    echo 'pie showData'
    echo '  title Open code scanning alerts by severity'
    jq -r --argjson ord "${SEV_ORDER}" "group_by(${SEV}) | map({s: (.[0] | ${SEV}), n: length})
      | sort_by(\$ord[.s] // 9) | .[] | \"  \\\"\(.s)\\\" : \(.n)\"" <<<"${code}"
    echo '```'
    echo

    echo "#### By tool"
    echo
    echo "| Tool | Open |"
    echo "| --- | ---: |"
    jq -r 'group_by(.tool.name) | map({t: .[0].tool.name, n: length}) | sort_by(-.n) | .[] | "| \(.t) | \(.n) |"' <<<"${code}"
    echo

    echo "#### Top rules"
    echo
    echo "| Rule | Description | Severity | Open |"
    echo "| --- | --- | --- | ---: |"
    jq -r --argjson top "${TOP}" "group_by(.rule.id) | map({id: .[0].rule.id, d: (.[0].rule.description // \"\"), s: (.[0] | ${SEV}), n: length})
      | sort_by(-.n) | .[:\$top] | .[] | \"| \`\(.id)\` | \(.d | gsub(\"\\\\|\"; \"\\\\|\")) | \(.s) | \(.n) |\"" <<<"${code}"
    echo

    echo "#### Open alerts (most severe first)"
    echo
    echo "| # | Severity | Rule | Location | Opened |"
    echo "| ---: | --- | --- | --- | --- |"
    jq -r --argjson ord "${SEV_ORDER}" --argjson top "${TOP}" "map(. + {_s: ${SEV}})
      | sort_by((\$ord[._s] // 9), .created_at) | .[:\$top] | .[]
      | \"| [\(.number)](\(.html_url)) | \(._s) | \`\(.rule.id)\` | \`\(.most_recent_instance.location.path // \"?\"):\(.most_recent_instance.location.start_line // \"\")\` | \(.created_at[:10]) |\"" <<<"${code}"
    echo
  fi

  # Trend: opened vs fixed per week, last 8 weeks
  if [[ "${code}" != "null" && "${closed}" != "null" ]]; then
    local trend
    trend="$(jq -rn --argjson open "${code}" --argjson fixed "${closed}" '
      def week: (fromdateiso8601 / 604800 | floor);
      (now / 604800 | floor) as $cur
      | [range($cur - 7; $cur + 1)] as $weeks
      | ($open + $fixed) as $all
      | {
          labels: [$weeks[] | (. * 604800 | strftime("%m-%d"))],
          opened: [$weeks[] as $w | [$all[] | select((.created_at | week) == $w)] | length],
          fixed:  [$weeks[] as $w | [$fixed[] | select(.fixed_at != null and ((.fixed_at | week) == $w))] | length]
        }
      | "  x-axis [\(.labels | map("\"\(.)\"") | join(", "))]\n  y-axis \"Alerts\"\n  bar [\(.opened | join(", "))]\n  line [\(.fixed | join(", "))]"')"
    echo "#### Trend (last 8 weeks)"
    echo
    echo "Bars: alerts opened per week. Line: alerts fixed per week."
    echo
    echo '```mermaid'
    echo 'xychart-beta'
    echo '  title "Code scanning alerts per week"'
    echo "${trend}"
    echo '```'
    echo
  fi

  # --- Dependabot ------------------------------------------------------------
  echo "### Dependabot"
  echo
  if [[ "${deps}" == "null" ]]; then
    echo "_Not available with this token (needs \"Dependabot alerts: read\")._"
  elif [[ "$(jq length <<<"${deps}")" -eq 0 ]]; then
    echo "No open alerts. :white_check_mark:"
  else
    echo "| Severity | Package | Ecosystem | Advisory | Manifest |"
    echo "| --- | --- | --- | --- | --- |"
    jq -r --argjson ord "${SEV_ORDER}" 'sort_by($ord[.security_advisory.severity] // 9) | .[]
      | "| \(.security_advisory.severity) | `\(.dependency.package.name)` | \(.dependency.package.ecosystem) | [\(.security_advisory.ghsa_id)](\(.html_url)) | `\(.dependency.manifest_path)` |"' <<<"${deps}"
  fi
  echo

  # --- Secret scanning -------------------------------------------------------
  echo "### Secret scanning"
  echo
  if [[ "${secrets}" == "null" ]]; then
    echo "_Not available with this token (needs \"Secret scanning alerts: read\") or secret scanning is disabled._"
  elif [[ "$(jq length <<<"${secrets}")" -eq 0 ]]; then
    echo "No open alerts. :white_check_mark:"
  else
    echo "| Secret type | Open |"
    echo "| --- | ---: |"
    jq -r 'group_by(.secret_type_display_name) | map({t: .[0].secret_type_display_name, n: length}) | sort_by(-.n) | .[] | "| \(.t) | \(.n) |"' <<<"${secrets}"
  fi
  echo
}

render_csv_header() { echo "repository,source,number,severity,rule_or_package,location,state,created_at,url"; }
render_csv() {
  local repo="$1" code="$2" deps="$3" secrets="$4"
  [[ "${code}" != "null" ]] && jq -r --arg r "${repo}" ".[] | [\$r, \"code-scanning\", .number, ${SEV}, .rule.id,
    \"\(.most_recent_instance.location.path // \"\"):\(.most_recent_instance.location.start_line // \"\")\", .state, .created_at, .html_url] | @csv" <<<"${code}"
  [[ "${deps}" != "null" ]] && jq -r --arg r "${repo}" '.[] | [$r, "dependabot", .number, .security_advisory.severity,
    .dependency.package.name, .dependency.manifest_path, .state, .created_at, .html_url] | @csv' <<<"${deps}"
  [[ "${secrets}" != "null" ]] && jq -r --arg r "${repo}" '.[] | [$r, "secret-scanning", .number, "secret",
    .secret_type_display_name, "", .state, .created_at, .html_url] | @csv' <<<"${secrets}"
  return 0
}

[[ "${FORMAT}" == "csv" ]] && render_csv_header
[[ -n "${OUT_DIR}" ]] && mkdir -p "${OUT_DIR}"

for repo in "${REPOS[@]}"; do
  code="$(fetch "${repo}" code)"
  closed="$(fetch "${repo}" code_closed)"
  deps="$(fetch "${repo}" deps)"
  secrets="$(fetch "${repo}" secrets)"

  if [[ -n "${OUT_DIR}" ]]; then
    for kind in code code_closed deps secrets; do
      case "${kind}" in
        code) data="${code}" ;; code_closed) data="${closed}" ;;
        deps) data="${deps}" ;; secrets) data="${secrets}" ;;
      esac
      if [[ "${data}" != "null" ]]; then
        printf '%s\n' "${data}" > "${OUT_DIR}/${repo//\//__}.${kind}.json"
      fi
    done
  fi

  if [[ "${FORMAT}" == "md" ]]; then
    render_md "${repo}" "${code}" "${closed}" "${deps}" "${secrets}"
  else
    render_csv "${repo}" "${code}" "${deps}" "${secrets}"
  fi
done
