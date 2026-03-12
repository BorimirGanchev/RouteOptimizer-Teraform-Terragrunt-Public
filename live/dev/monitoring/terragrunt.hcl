terraform {
  source = "../../../modules/monitoring"
}

include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  parent_locals = read_terragrunt_config(find_in_parent_folders("root.hcl"))
  environment   = local.parent_locals.locals.environment
  app_name      = local.parent_locals.locals.app_name
}

dependency "common" {
  config_path = "../common"
  mock_outputs = {
    github_connection_arn = "arn:aws:codestar-connections:us-east-1:123456789012:connection/00000000-0000-0000-0000-000000000000"
    account_id            = "123456789012"
    region                = "us-east-1"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "vpc" {
  config_path = "../vpc"
  mock_outputs = {
    nat_gateway_ids = ["nat-00000000000000000"]
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "ecs" {
  config_path = "../ecs"
  mock_outputs = {
    cluster_name    = "route-optimizer-dev"
    alb_arn         = "arn:aws:elasticloadbalancing:us-east-1:000000000000:loadbalancer/app/dev-placeholder/0000000000000000"
    frontend_tg_arn = "arn:aws:elasticloadbalancing:us-east-1:000000000000:targetgroup/dev-placeholder/0000000000000000"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "documentDB" {
  config_path = "../documentDB"
  mock_outputs = {
    cluster_id = "docdb-dev"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

inputs = {
  app_name         = local.app_name
  environment      = local.environment
  region           = dependency.common.outputs.region
  alarm_emails     = local.parent_locals.locals.notification_emails
  ecs_cluster_name = dependency.ecs.outputs.cluster_name
  ecs_services = {
    "frontend"   = "${local.app_name}-${local.environment}-frontend"
    "backend"    = "${local.app_name}-${local.environment}-backend"
    "algorithms" = "${local.app_name}-${local.environment}-algorithms"
  }
  alb_arn                 = dependency.ecs.outputs.alb_arn
  alb_target_group_arn    = dependency.ecs.outputs.frontend_tg_arn
  docdb_cluster_id        = dependency.documentDB.outputs.cluster_id
  nat_gateway_ids         = dependency.vpc.outputs.nat_gateway_ids
  request_count_threshold = 5
}
