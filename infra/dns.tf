# Route 53. Either this stack owns the zone (create_zone=true → point the
# registrar's NS at output.zone_name_servers) or the zone already exists in this
# account and is looked up by name.

resource "aws_route53_zone" "primary" {
  count = var.create_zone ? 1 : 0
  name  = var.zone_name
}

data "aws_route53_zone" "existing" {
  count        = var.create_zone ? 0 : 1
  name         = var.zone_name
  private_zone = false
}

locals {
  zone_id = var.create_zone ? aws_route53_zone.primary[0].zone_id : data.aws_route53_zone.existing[0].zone_id
}

resource "aws_route53_record" "console" {
  zone_id = local.zone_id
  name    = var.console_domain
  type    = "A"
  ttl     = 300
  records = [aws_lightsail_static_ip.console.ip_address]
}
