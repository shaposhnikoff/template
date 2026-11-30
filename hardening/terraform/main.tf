# Security baseline for existing repositories. Mirrors hardening/apply-hardening.sh.
#
#   export GITHUB_TOKEN=$(gh auth token)
#   terraform init && terraform plan
#
# Repositories are imported, not created. Review the first plan carefully:
# attributes not set here (description, topics…) will be reconciled to these values.

import {
  for_each = var.repositories
  to       = github_repository.this[each.key]
  id       = each.key
}

resource "github_repository" "this" {
  for_each = var.repositories
  name     = each.key

  has_issues      = true
  has_discussions = true

  # Merge settings: squash only, PR title becomes the commit message
  allow_squash_merge          = true
  allow_merge_commit          = false
  allow_rebase_merge          = false
  allow_auto_merge            = true
  allow_update_branch         = true
  delete_branch_on_merge      = true
  squash_merge_commit_title   = "PR_TITLE"
  squash_merge_commit_message = "PR_BODY"

  security_and_analysis {
    secret_scanning {
      status = "enabled"
    }
    secret_scanning_push_protection {
      status = "enabled"
    }
    secret_scanning_non_provider_patterns {
      status = "enabled"
    }
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [description, homepage_url, topics, visibility, template, pages]
  }
}

resource "github_repository_vulnerability_alerts" "this" {
  for_each   = var.repositories
  repository = github_repository.this[each.key].name
  enabled    = true
}

resource "github_repository_dependabot_security_updates" "this" {
  for_each   = var.repositories
  repository = github_repository.this[each.key].name
  enabled    = true

  depends_on = [github_repository_vulnerability_alerts.this]
}

resource "github_workflow_repository_permissions" "this" {
  for_each                         = var.repositories
  repository                       = github_repository.this[each.key].name
  default_workflow_permissions     = "read"
  can_approve_pull_request_reviews = false
}

resource "github_actions_repository_permissions" "this" {
  for_each             = var.repositories
  repository           = github_repository.this[each.key].name
  enabled              = true
  allowed_actions      = "selected"
  sha_pinning_required = each.value.require_sha_pinning

  allowed_actions_config {
    github_owned_allowed = true
    verified_allowed     = true
    patterns_allowed     = distinct(concat(var.allowed_action_patterns, each.value.extra_allowed_actions))
  }
}

resource "github_issue_labels" "this" {
  for_each   = var.repositories
  repository = github_repository.this[each.key].name

  dynamic "label" {
    for_each = var.labels
    content {
      name        = label.key
      color       = label.value.color
      description = label.value.description
    }
  }
}
