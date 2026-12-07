# Console RUNBOOK (prod ops)

Audience: whoever gets the alarm e-mail. The stack: one Lightsail box →
Docker Compose (`console` = Streamlit, `caddy` = TLS proxy) → Supabase prod DB
(`boeysdpistpvdvcwzddm`, us-west-1). Infra defined in `infra/` (Terraform).

## Access

- SSH: `ssh deploy@<static-ip>` (key-only; IP = `terraform output static_ip`).
- App checkout on the box: `/opt/console/app`. Secrets: `/opt/console/app/.env`
  (app) and `/opt/console/backup.env` (S3 creds) — 0600, never in git.

## Everyday commands

```bash
cd /opt/console/app
docker compose ps                      # both services should be Up (console: healthy)
docker compose logs -f console        # app logs
docker compose logs -f caddy          # TLS / proxy logs
docker compose restart console        # restart just the app
scripts/deploy.sh                     # update to origin/main + rebuild
```

Health endpoint (what the Route 53 check probes): `https://<domain>/_stcore/health` → `ok`.

## Alarms — what each one means

| Alarm | Meaning | First moves |
|---|---|---|
| `…-https-down` (SNS mail) | Console not answering over HTTPS | `docker compose ps` / `logs console`; cert? (`logs caddy`); box up at all? |
| `…-status-check` (Lightsail) | The VM itself failed AWS's checks | Lightsail console → reboot instance |
| `…-cpu-high` | Sustained ≥90% CPU | A runaway export/import? `docker stats`; restart console |
| `…-burst-capacity-low` | Burst credits nearly gone — box about to crawl | Transient load? If recurring, move up a bundle (`infra/variables.tf`) |
| Budget 80%/100% | Account spend past threshold | Cost Explorer; anything created outside Terraform? |

## Known failure modes

- **Exit 139 / every session dies after login — the pyarrow lesson.**
  2026-07-13: an unpinned rebuild pulled pyarrow 25.0.0, which segfaulted
  `libarrow` on every real browser session; AppTest and imports did NOT
  reproduce it. `requirements.txt` is pinned exact since then. **Verify any
  dependency bump with a real browser login, one package at a time.** Symptom
  signature: container restarts on dashboard render, kernel log shows
  `segfault … libarrow`, users report "login bounces back".
- **Cert not provisioning.** Caddy needs: DNS A record live → this IP, ports
  80+443 open, `CONSOLE_DOMAIN` set (comes from `/opt/console/deploy.env` via
  deploy.sh). `docker compose logs caddy` names the ACME failure. Let's Encrypt
  rate limits: don't delete the `caddy_data` volume casually — it holds the
  ACME account + certs.
- **Login loops / DB errors.** Supabase outage or paused project (free tier
  pauses after inactivity — shouldn't happen with nightly backups hitting it,
  but check status.supabase.com and the dashboard).
- **Disk full.** `df -h`; `docker system df`; old images: `docker image prune -a`
  (safe: deploy rebuilds); local dumps live in `/opt/console/backups` (last 7).

## Backups

- Nightly 09:10 UTC cron (`/etc/cron.d/console-backup`) runs
  `scripts/backup_db.sh`: `pg_dump -Fc --schema=public` → local
  `/opt/console/backups/` (last 7) + `s3://<bucket>/pg/` (30 d → IA, expires 180 d).
- Log: `/var/log/console-backup.log`. **Check it after any deploy that touches
  the backup path, and once a month regardless** — a silently failing backup is
  the classic disaster precursor.
- Manual run: `sudo -u deploy /opt/console/app/scripts/backup_db.sh`.

### Restore (practice this once before you need it)

```bash
# 1. Fetch a dump (your own admin AWS creds — the box's backup key can't read):
aws s3 cp s3://<bucket>/pg/prod_public_YYYY-MM-DD.dump /tmp/restore.dump

# 2. Restore into the TARGET db (ask: restore-in-place, or into dev first? —
#    default to dev first, always):
docker run --rm -v /tmp/restore.dump:/r.dump -e DSN postgres:17-alpine \
  sh -c 'pg_restore --clean --if-exists --no-owner -d "$DSN" /r.dump'
```

`--clean` drops objects before recreating: on prod this is a **full overwrite**
of schema `public`. For partial recovery, `pg_restore -l` + `-L` to cherry-pick.

## Secret rotation

- **Supabase service-role key**: Supabase dashboard → Settings → API → rotate;
  update `/opt/console/app/.env`; `docker compose up -d console`. The old key
  dies instantly — expect a minute of user-creation breakage, nothing else.
- **DB password**: Supabase → Settings → Database → reset; update
  `DATABASE_URL` in `.env`; restart console. The backup cron reads the same
  file — nothing else to touch.
- **Backup AWS key**: `terraform apply -replace=aws_iam_access_key.backup`,
  then refill `/opt/console/backup.env`.

## Deploys

- Normal path: merge to `main` → CI → the deploy workflow SSHes in and runs
  `scripts/deploy.sh` (clone-or-reset to origin/main, rebuild, wait for
  healthy). Manual fallback: SSH in, `/opt/console/app/scripts/deploy.sh`.
- The checkout is a deploy artifact: **local edits on the box are discarded**
  by the next deploy (`git reset --hard`) — config belongs in `.env` /
  `deploy.env`, fixes belong in git.
- Rollback: `cd /opt/console/app && git reset --hard <good-sha> &&
  docker compose up -d --build console` (then revert properly in git — the next
  deploy resets to origin/main).
