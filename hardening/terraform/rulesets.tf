# Same rules as .github/rulesets/*.json.

locals {
  github_actions_app_id = 15368 # status checks must come from GitHub Actions (anti-spoofing)
  repository_admin_role = 5     # RepositoryRole id for "Admin"
}

resource "github_repository_ruleset" "main" {
  for_each    = var.repositories
  name        = "main-branch-protection"
  repository  = github_repository.this[each.key].name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  # Admins may merge a PR without the required review (solo maintainers),
  # but cannot push directly to main.
  bypass_actors {
    actor_id    = local.repository_admin_role
    actor_type  = "RepositoryRole"
    bypass_mode = "pull_request"
  }

  rules {
    deletion                = true
    non_fast_forward        = true
    required_linear_history = true
    required_signatures     = each.value.require_signed_commits

    pull_request {
      required_approving_review_count   = each.value.required_approvals
      dismiss_stale_reviews_on_push     = true
      require_code_owner_review         = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
      allowed_merge_methods             = ["squash"]
    }

    dynamic "required_status_checks" {
      for_each = length(each.value.required_checks) > 0 ? [1] : []
      content {
        strict_required_status_checks_policy = true

        dynamic "required_check" {
          for_each = toset(each.value.required_checks)
          content {
            context        = required_check.value
            integration_id = local.github_actions_app_id
          }
        }
      }
    }

    dynamic "required_code_scanning" {
      for_each = each.value.require_codeql ? [1] : []
      content {
        required_code_scanning_tool {
          tool                      = "CodeQL"
          security_alerts_threshold = "high_or_higher"
          alerts_threshold          = "errors"
        }
      }
    }
  }
}

resource "github_repository_ruleset" "release_tags" {
  for_each    = var.repositories
  name        = "release-tags-protection"
  repository  = github_repository.this[each.key].name
  target      = "tag"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/tags/v*"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true
    update           = true
  }
}
