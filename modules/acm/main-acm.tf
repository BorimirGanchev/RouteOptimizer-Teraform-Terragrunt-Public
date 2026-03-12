data "aws_route53_zone" "main" {
  name         = "${var.environment}.${var.app_name}.${var.main_domain}"
  private_zone = false
}
