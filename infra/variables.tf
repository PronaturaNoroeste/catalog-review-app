variable "aws_region" {
  description = <<-EOT
    Region for Lightsail + the backup bucket. Lightsail does NOT exist in
    us-west-1 (where the Supabase prod project lives, aws-1-us-west-1), so the
    default is the adjacent us-west-2 (Oregon). Latency console→DB is a few ms
    either way.
  EOT
  type        = string
  default     = "us-west-2"
}

variable "availability_zone" {
  description = "Lightsail AZ. Empty = '<region>a'."
  type        = string
  default     = ""
}

variable "name_prefix" {
  description = "Prefix for every resource name."
  type        = string
  default     = "pno-console"
}

variable "blueprint_id" {
  description = "Lightsail OS image. ubuntu_24_04 verified available 2026-12."
  type        = string
  default     = "ubuntu_24_04"
}

variable "bundle_id" {
  description = <<-EOT
    Lightsail plan (live prices 2026-12, dual-stack):
      nano_3_0  — $5/mo,  512 MB, 2 vCPU, 20 GB  (too small: pandas+pyarrow)
      micro_3_0 — $7/mo,  1 GB,   2 vCPU, 40 GB  (workable, tight)
      small_3_0 — $12/mo, 2 GB,   2 vCPU, 60 GB  (recommended default)
    Changing bundle_id later REPLACES the instance (state lives in the DB +
    the decisions volume, so that's survivable but needs a redeploy).
  EOT
  type        = string
  default     = "small_3_0"
}

variable "ssh_public_key" {
  description = "OpenSSH public key for the 'ubuntu' (Lightsail key pair) and 'deploy' users."
  type        = string
}

variable "ssh_allowed_cidrs" {
  description = <<-EOT
    CIDRs allowed to reach port 22. DEFAULT IS OPEN TO THE WORLD — key-only auth
    + fail2ban make that tolerable, but if the admins have stable IPs, narrow it
    (e.g. ["189.123.0.0/16"]). GitHub Actions deploys over SSH, so a narrow list
    must either include a self-hosted runner's IP or you switch CD to manual.
  EOT
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "console_domain" {
  description = "FQDN the console serves on (e.g. consola.pronatura-noroeste.org). Caddy provisions the TLS cert for exactly this name."
  type        = string
}

variable "create_zone" {
  description = <<-EOT
    true  = create the Route 53 hosted zone var.zone_name here (then point the
            registrar's NS records at the zone's name servers — see outputs).
    false = the zone already exists in THIS AWS account; it is looked up by name.
  EOT
  type        = bool
  default     = true
}

variable "zone_name" {
  description = "Apex of the hosted zone (e.g. pronatura-noroeste.org). console_domain must sit under it."
  type        = string
}

variable "alert_email" {
  description = "Where alarm + budget mail goes. SNS and Lightsail each send a confirmation mail that MUST be accepted."
  type        = string
}

variable "monthly_budget_usd" {
  description = "AWS Budgets monthly cost ceiling; mails alert_email at 80% and 100% of actual spend."
  type        = number
  default     = 15
}

variable "enable_uptime_alarm" {
  description = "Route 53 HTTPS health check on the console + CloudWatch alarm (≈ $1/mo). The only alert that catches 'box up, app down'."
  type        = bool
  default     = true
}

variable "enable_lightsail_alarms" {
  description = <<-EOT
    CPU / status-check / burst-capacity alarms (free, via a CloudFormation stack —
    the AWS provider has no Lightsail-alarm resource). PREREQUISITE: a VERIFIED
    e-mail contact method in the Lightsail region, or stack creation fails:
      aws lightsail create-contact-method --region <region> \
        --protocol Email --contact-endpoint <alert_email>
    (then click the link AWS mails you).
  EOT
  type        = bool
  default     = true
}
