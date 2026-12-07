output "static_ip" {
  description = "Public IP of the console (the Route 53 A record already points here)."
  value       = aws_lightsail_static_ip.console.ip_address
}

output "console_url" {
  value = "https://${var.console_domain}"
}

output "zone_name_servers" {
  description = "When create_zone=true: set these as the NS records at the domain registrar."
  value       = var.create_zone ? aws_route53_zone.primary[0].name_servers : null
}

output "backup_bucket" {
  value = aws_s3_bucket.backups.bucket
}

output "backup_access_key_id" {
  description = "Goes into /opt/console/backup.env on the instance."
  value       = aws_iam_access_key.backup.id
  sensitive   = true
}

output "backup_secret_access_key" {
  description = "Goes into /opt/console/backup.env on the instance. Never commit/print."
  value       = aws_iam_access_key.backup.secret
  sensitive   = true
}

output "instance_name" {
  value = aws_lightsail_instance.console.name
}
