# Restore the DB from a snapshot. Several snapshots with a date stamp in the name
data "external" "docdb_snapshot_info" {
  program = [
    "bash", "-c",
    <<-EOT
      SNAPSHOT=$(aws docdb describe-db-cluster-snapshots \
        --snapshot-type manual \
        --query "DBClusterSnapshots[?starts_with(DBClusterSnapshotIdentifier, '${var.environment}-${var.app_name}-docdb-final-snapshot-') && Status=='available'] | sort_by(@, &SnapshotCreateTime) | [-1].DBClusterSnapshotIdentifier" \
        --output text)

      if [ "$SNAPSHOT" == "None" ] || [ -z "$SNAPSHOT" ]; then
        echo '{ "SnapshotExists": "false", "SnapshotIdentifier": null }'
      else
        echo "{ \"SnapshotExists\": \"true\", \"SnapshotIdentifier\": \"$SNAPSHOT\" }"
      fi
    EOT
  ]
}

locals {
  docdb_snapshot_exists     = data.external.docdb_snapshot_info.result["SnapshotExists"] == "true"
  docdb_snapshot_identifier = data.external.docdb_snapshot_info.result["SnapshotIdentifier"]
}

# Parameter Store values (retain for legacy consumers)
resource "aws_ssm_parameter" "docdb_cluster_username" {
  name  = "/DocumentDB/docdb-cluster-username"
  type  = "String"
  value = "routingoptimizer"
}
resource "aws_ssm_parameter" "docdb_cluster_password" {
  name  = "/DocumentDB/docdb-cluster-password"
  type  = "SecureString"
  value = "routingoptimizer"
}
resource "aws_ssm_parameter" "docdb_mongo_database_name" {
  name  = "/DocumentDB/docdb-mongo-database-name"
  type  = "String"
  value = "routingoptimizer"
}

# Subnet group using passed private subnets (first 3)
locals { first_three_private = slice(var.private_subnet_ids, 0, 3) }
resource "aws_docdb_subnet_group" "mongo" {
  name        = "${var.environment}-${var.app_name}-docdb-private"
  subnet_ids  = local.first_three_private
  description = "Private Subnet group for the DocumentDB cluster"
  tags        = { Name = "${var.environment}-${var.app_name}-dbsubnetgroup-aurora-private" }
}

resource "aws_docdb_cluster_parameter_group" "disable_tls" {
  name        = "${var.environment}-${var.app_name}-docdb-disable-tls"
  family      = "docdb5.0"
  description = "Parameter group with TLS disabled for DocumentDB"
  parameter {
    name  = "tls"
    value = "disabled"
  }
}

resource "aws_docdb_cluster" "mongo" {
  apply_immediately               = true
  cluster_identifier              = "${var.environment}-${var.app_name}-mongo"
  db_subnet_group_name            = aws_docdb_subnet_group.mongo.name
  deletion_protection             = false
  enabled_cloudwatch_logs_exports = ["audit", "profiler"]
  engine                          = "docdb"
  engine_version                  = "5.0.0"
  port                            = 27017
  backup_retention_period         = 1
  preferred_backup_window         = "00:00-00:30"
  preferred_maintenance_window    = "sun:23:29-sun:23:59"
  vpc_security_group_ids          = [var.docdb_sg_id]
  
  # Restore from the final snapshot if exists
  final_snapshot_identifier       = "${var.environment}-${var.app_name}-docdb-final-snapshot-${replace(timestamp(), ":", "-")}"
  skip_final_snapshot             = false
  
  # Use snapshot if exists (only used during initial creation)
  snapshot_identifier = local.docdb_snapshot_exists ? local.docdb_snapshot_identifier : null
  # Credentials are only used when creating from scratch (not from snapshot)
  master_username     = local.docdb_snapshot_exists ? null : aws_ssm_parameter.docdb_cluster_username.value
  master_password     = local.docdb_snapshot_exists ? null : aws_ssm_parameter.docdb_cluster_password.value
  
  db_cluster_parameter_group_name = aws_docdb_cluster_parameter_group.disable_tls.name
  
  lifecycle {
    # Ignore changes to these attributes after initial creation
    # snapshot_identifier: only used during initial creation
    # master_password: to prevent drift when cluster already exists
    ignore_changes = [snapshot_identifier, master_password]
  }
}

resource "aws_docdb_cluster_instance" "mongo" {
  count              = 1
  identifier         = "${var.environment}-${var.app_name}-mongo-${count.index}"
  cluster_identifier = aws_docdb_cluster.mongo.id
  instance_class     = "db.t4g.medium"
  apply_immediately  = true
  ca_cert_identifier = "rds-ca-rsa4096-g1"
}

resource "aws_ssm_parameter" "docdb_primary_instance_endpoint" {
  name  = "/DocumentDB/docdb-primary-instance-endpoint"
  type  = "String"
  value = aws_docdb_cluster.mongo.endpoint
}
resource "aws_ssm_parameter" "docdb_cluster_connection_string" {
  name  = "/DocumentDB/docdb-cluster-connection-string"
  type  = "String"
  value = "mongodb://${aws_ssm_parameter.docdb_cluster_username.value}:${aws_ssm_parameter.docdb_cluster_password.value}@${aws_docdb_cluster.mongo.endpoint}:27017/?tls=true&tlsCAFile=global-bundle.pem&replicaSet=rs0&readPreference=secondaryPreferred&retryWrites=false"
}

resource "aws_sns_topic" "docdb" {
  name            = "${var.environment}-${var.app_name}-mongo-topic"
  delivery_policy = <<EOF
{"http":{"defaultHealthyRetryPolicy":{"minDelayTarget":20,"maxDelayTarget":20,"numRetries":3,"numMaxDelayRetries":0,"numNoDelayRetries":0,"numMinDelayRetries":0,"backoffFunction":"linear"},"disableSubscriptionOverrides":false}}
EOF
}

data "aws_iam_policy_document" "sns_topic_policy_docdb" {
  policy_id = "__default_policy_ID"
  statement {
    actions = ["SNS:Subscribe", "SNS:SetTopicAttributes", "SNS:RemovePermission", "SNS:Receive", "SNS:Publish", "SNS:ListSubscriptionsByTopic", "SNS:GetTopicAttributes", "SNS:DeleteTopic", "SNS:AddPermission"]
    condition {
      test     = "StringEquals"
      variable = "AWS:SourceOwner"
      values   = [var.account_id]
    }
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    resources = [aws_sns_topic.docdb.arn]
    sid       = "__default_statement_ID"
  }
}

resource "aws_sns_topic_policy" "docdb" {
  arn    = aws_sns_topic.docdb.arn
  policy = data.aws_iam_policy_document.sns_topic_policy_docdb.json
}

# SNS topic subscriptions for email notifications
resource "aws_sns_topic_subscription" "docdb" {
  for_each  = toset(var.notification_emails)
  topic_arn = aws_sns_topic.docdb.arn
  protocol  = "email"
  endpoint  = each.value
}

# DocumentDB event subscription for monitoring
resource "aws_docdb_event_subscription" "docdb" {
  name             = "${var.environment}-${var.app_name}-mongo-event"
  enabled          = true
  event_categories = ["creation", "failure"]
  source_type      = "db-cluster"
  source_ids       = [aws_docdb_cluster.mongo.id]
  sns_topic_arn    = aws_sns_topic.docdb.arn
}
