
output "documentDB_cluster_endpoint" {
  value       = aws_docdb_cluster.mongo.endpoint
  description = "Endpoint of the DocumentDB cluster"
}

output "documentDB_reader_endpoint" {
  value       = aws_docdb_cluster.mongo.reader_endpoint
  description = "A read-only endpoint of the DocumentDB cluster, automatically load-balanced across replicas"
}

output "documentDB_connection_string" {
  value     = "mongodb://${aws_ssm_parameter.docdb_cluster_username.value}:${aws_ssm_parameter.docdb_cluster_password.value}@${aws_docdb_cluster.mongo.endpoint}:27017/Route-Optimizer?authMechanism=SCRAM-SHA-1&replicaSet=rs0&readPreference=secondaryPreferred&retryWrites=false"
  sensitive = true
}

output "cluster_id" {
  description = "DocumentDB cluster identifier"
  value       = aws_docdb_cluster.mongo.id
}