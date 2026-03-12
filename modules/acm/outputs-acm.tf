output "certificate_arn" { value = aws_acm_certificate.server_cert.arn }
output "zone_id" { value = data.aws_route53_zone.main.zone_id }