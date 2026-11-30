terraform {
  required_version = ">= 1.7.0" # for_each in import blocks

  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }
}

# Authenticates with GITHUB_TOKEN (or `gh auth token`) from the environment.
provider "github" {
  owner = var.owner
}
