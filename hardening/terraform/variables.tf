variable "owner" {
  description = "GitHub user or organisation that owns the repositories."
  type        = string
}

variable "repositories" {
  description = "Existing repositories to harden. Keys are repository names."
  type = map(object({
    required_checks        = optional(list(string), ["actionlint", "yamllint", "markdownlint", "zizmor", "Analyze (actions)", "dependency-review", "semantic-title"])
    required_approvals     = optional(number, 1)
    require_signed_commits = optional(bool, true)
  }))
}

variable "allowed_action_patterns" {
  description = "Third-party actions allowed in addition to GitHub-owned and verified creators."
  type        = list(string)
  default = [
    "step-security/harden-runner@*",
    "raven-actions/actionlint@*",
    "DavidAnson/markdownlint-cli2-action@*",
    "zizmorcore/zizmor-action@*",
    "ossf/scorecard-action@*",
    "amannn/action-semantic-pull-request@*",
  ]
}

variable "labels" {
  description = "Labels used by issue forms, the labeler and release notes."
  type        = map(object({ color = string, description = string }))
  default = {
    bug             = { color = "d73a4a", description = "Something is not working" }
    triage          = { color = "fbca04", description = "Needs triage by a maintainer" }
    enhancement     = { color = "a2eeef", description = "New feature or request" }
    documentation   = { color = "0075ca", description = "Documentation changes" }
    accessibility   = { color = "5319e7", description = "Accessibility barrier or improvement" }
    security        = { color = "b60205", description = "Security-related change" }
    dependencies    = { color = "0366d6", description = "Dependency updates" }
    ci              = { color = "1d76db", description = "CI/CD and repository automation" }
    breaking-change = { color = "e11d21", description = "Breaking change" }
    skip-changelog  = { color = "cccccc", description = "Exclude from release notes" }
    pinned          = { color = "006b75", description = "Never marked stale" }
  }
}
