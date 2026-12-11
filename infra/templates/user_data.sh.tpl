#!/bin/bash
# First-boot provisioning (Lightsail user_data, runs once as root).
# No secrets here — this script is readable via the Lightsail API. The operator
# fills /opt/console/backup.env + /opt/console/app/.env afterwards (README step 4).
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update
# docker.io + docker-compose-v2 from Ubuntu 24.04 repos: older than Docker's own
# apt repo but zero moving parts, and `docker compose` v2 is all the app needs.
apt-get install -y --no-install-recommends \
  docker.io docker-compose-v2 git fail2ban unattended-upgrades curl unzip

systemctl enable --now docker fail2ban

# --- 2 GB swap: safety net for pandas/pyarrow export spikes ------------------
# (slow swap beats the OOM-killer restarting the console mid-export)
if ! swapon --show | grep -q /swapfile; then
  fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
  sysctl -w vm.swappiness=10
  echo 'vm.swappiness=10' > /etc/sysctl.d/90-swappiness.conf
fi

# --- automatic security updates -------------------------------------------
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

# --- deploy user (CI/CD + operator shell; docker group = effectively root) --
useradd -m -s /bin/bash deploy || true
usermod -aG docker deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
cat > /home/deploy/.ssh/authorized_keys <<'EOF'
${ssh_public_key}
EOF
chown deploy:deploy /home/deploy/.ssh/authorized_keys
chmod 600 /home/deploy/.ssh/authorized_keys

# --- SSH hardening ----------------------------------------------------------
cat > /etc/ssh/sshd_config.d/99-hardening.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF
systemctl reload ssh || systemctl reload sshd || true

# --- AWS CLI v2 (for the S3 backup upload) ----------------------------------
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp
/tmp/aws/install
rm -rf /tmp/aws /tmp/awscliv2.zip

# --- app + backup layout -----------------------------------------------------
# /opt/console/app      ← git checkout (scripts/deploy.sh clones on first run)
# /opt/console/backups  ← local dump retention (last 7)
install -d -o deploy -g deploy /opt/console /opt/console/backups

# Compose interpolation needs CONSOLE_DOMAIN; deploy.sh sources this file.
cat > /opt/console/deploy.env <<'EOF'
CONSOLE_DOMAIN=${console_domain}
EOF
chown deploy:deploy /opt/console/deploy.env

# Backup credentials placeholder — fill the two AWS keys from
# `terraform output backup_access_key_id` / `backup_secret_access_key`.
if [ ! -f /opt/console/backup.env ]; then
  cat > /opt/console/backup.env <<'EOF'
# Credentials for the nightly S3 backup upload (scripts/backup_db.sh).
# FILL IN the two keys, then: sudo -u deploy /opt/console/app/scripts/backup_db.sh
BACKUP_BUCKET=${backup_bucket}
AWS_DEFAULT_REGION=${aws_region}
AWS_ACCESS_KEY_ID=
AWS_SECRET_ACCESS_KEY=
EOF
  chown deploy:deploy /opt/console/backup.env
  chmod 600 /opt/console/backup.env
fi

# --- nightly backup cron (09:10 UTC ≈ 02:10 in BCS, low tide for the console) —
cat > /etc/cron.d/console-backup <<'EOF'
10 9 * * * deploy /opt/console/app/scripts/backup_db.sh >> /var/log/console-backup.log 2>&1
EOF
touch /var/log/console-backup.log
chown deploy:deploy /var/log/console-backup.log
