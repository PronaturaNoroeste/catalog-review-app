locals {
  az            = var.availability_zone != "" ? var.availability_zone : "${var.aws_region}a"
  instance_name = "${var.name_prefix}-vps"
}

data "aws_caller_identity" "current" {}

resource "aws_lightsail_key_pair" "console" {
  name       = "${var.name_prefix}-key"
  public_key = var.ssh_public_key
}

resource "aws_lightsail_instance" "console" {
  name              = local.instance_name
  availability_zone = local.az
  blueprint_id      = var.blueprint_id
  bundle_id         = var.bundle_id
  key_pair_name     = aws_lightsail_key_pair.console.name

  # First-boot provisioning only (Docker, deploy user, hardening, backup cron).
  # No secrets in here — user_data is readable via the Lightsail API; the
  # operator fills /opt/console/backup.env and /opt/console/app/.env by hand
  # (see infra/README.md step 4).
  user_data = templatefile("${path.module}/templates/user_data.sh.tpl", {
    ssh_public_key = var.ssh_public_key
    console_domain = var.console_domain
    backup_bucket  = aws_s3_bucket.backups.bucket
    aws_region     = var.aws_region
  })
}

resource "aws_lightsail_static_ip" "console" {
  name = "${var.name_prefix}-ip"
}

resource "aws_lightsail_static_ip_attachment" "console" {
  static_ip_name = aws_lightsail_static_ip.console.name
  instance_name  = aws_lightsail_instance.console.name
}

# Instance firewall: Caddy answers 80/443 for the world; 22 per var (see the
# warning on ssh_allowed_cidrs).
resource "aws_lightsail_instance_public_ports" "console" {
  instance_name = aws_lightsail_instance.console.name

  port_info {
    protocol  = "tcp"
    from_port = 22
    to_port   = 22
    cidrs     = var.ssh_allowed_cidrs
  }

  port_info {
    protocol  = "tcp"
    from_port = 80
    to_port   = 80
    cidrs     = ["0.0.0.0/0"]
  }

  port_info {
    protocol  = "tcp"
    from_port = 443
    to_port   = 443
    cidrs     = ["0.0.0.0/0"]
  }
}
