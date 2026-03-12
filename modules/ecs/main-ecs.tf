// Obtaining secrets from the Secrets Manager
data "aws_secretsmanager_secret" "VITE_GOOGLE_API_KEY" {
  name = "VITE_GOOGLE_API_KEY"
}
data "aws_secretsmanager_secret_version" "VITE_GOOGLE_API_KEY" {
  secret_id = data.aws_secretsmanager_secret.VITE_GOOGLE_API_KEY.id
}

# Route53 zone used for ALB DNS
data "aws_route53_zone" "main" {
  name         = "${var.environment}.${var.app_name}.${var.main_domain}"
  private_zone = false
}