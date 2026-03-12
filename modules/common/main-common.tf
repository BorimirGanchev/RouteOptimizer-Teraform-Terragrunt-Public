# This module provides common data sources that can be reused across environments.
# Purpose: Centralize dynamic resource lookups to avoid hardcoding values.

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

# Fetch CodeStar connection by name (assumes connection exists)
# This avoids hardcoding the ARN in each environment's root.hcl
data "aws_codestarconnections_connection" "github" {
  name = var.github_connection_name
}
