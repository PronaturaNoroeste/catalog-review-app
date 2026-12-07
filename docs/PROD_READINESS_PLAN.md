# Production readiness plan — AWS deployment (Lightsail + Route 53, Terraform)

_Drafted 2026-12-07. Scope: take the already-working stack (Streamlit console in Docker+Caddy,
Supabase prod DB, Expo tablet APK v1.0.4) from "running on a borrowed VPS without TLS" to a
properly provisioned, monitored, secured, documented AWS deployment. Supabase stays as the DB._

## Brainstorm — everything prod needs, by area

### Infrastructure (AWS, Terraform)
- **Lightsail instance** (Ubuntu 24.04, Docker + Compose via cloud-init), static IP,
  instance-level firewall: 22 (restrictable CIDR), 80, 443 only.
- **Route 53**: hosted zone + A record for the console hostname; Caddy then auto-provisions TLS.
- **Backups (R6, finally)**: S3 bucket (versioned, lifecycle 30d→IA, 180d expire) + nightly
  `pg_dump` cron on the instance (Supabase free tier has **no** dashboard backups). Dedicated
  IAM user restricted to `s3:PutObject` on that bucket.
- **Alarms**: Lightsail CPU/burst-capacity alarms → SNS e-mail. Optional Route 53 health check.
- **AWS Budget** with e-mail alert (cost guard for an unattended account).
- **Terraform**: `infra/` with variables for domain, instance size, alert e-mail; local state
  (S3 backend optional/commented). Nothing applied without the owner's go-ahead (costs).

### Security
- **Login rate-limiting** (app-level): per-identity throttle with lockout/backoff in
  `console_auth.py` — Supabase's gotrue has some throttling, but the console is the exposed surface.
- **Session idle timeout** (Streamlit sessions otherwise live as long as the tab).
- **Bootstrap gate**: "console open until first admin exists" is correct for day-0 but a
  footgun in prod — gate it behind an explicit env flag.
- **Caddy security headers**: HSTS, X-Frame-Options, X-Content-Type-Options, Referrer-Policy.
- **Host hardening** (cloud-init): unattended-upgrades, SSH key-only, fail2ban.
- Secrets stay in server-side `.env` only (already the design; service-role key never in images).

### Monitoring / error handling
- Container healthchecks (already present) + restart policies (present).
- **Docker log rotation** (json-file max-size/max-file — unbounded today).
- Lightsail metric alarms (above); `docs/RUNBOOK.md`: how to read logs, restart, restore a backup,
  known failure modes (the pyarrow 25 segfault taught us: verify dep bumps in a real browser).

### CI/CD (GitHub Actions)
- **CI** on push/PR: ruff lint, `pytest -m "not db"` (DB-free unit suite), `docker build`.
- **CD**: deploy workflow (push to main → GitHub *production* environment with required
  reviewer → SSH to the Lightsail box → `git pull && docker compose up -d --build`).
- Test hygiene: `db` marker separating DSN-dependent tests; fix the stale
  `test_users_formato.py` collection failure.

### Legal / privacy
- **Aviso de privacidad** (LFPDPPP, México — Pronatura Noroeste, A.C.): integral + simplificado,
  covering console users *and* técnicos' data captured by the tablet (names, GPS of faenas).
- Data-retention & access policy; internal-use terms.
- Public privacy-policy URL (required by Play Store): served at `/privacidad` on the console domain.

### Mobile app store readiness (audit only — no publishing)
- **Play Store**: needs AAB (not APK), Play Console account (one-time US$25), target API level
  compliance, data-safety form, privacy-policy URL, signed release. Internal tool → *closed
  testing / internal track* is likely the right channel, if Play at all.
- **Huawei AppGallery**: APK accepted, AGC developer account, app is already GMS-free
  (MapLibre/OSM, no FCM) so no HMS work expected.
- Deliverable: `STORE_READINESS.md` audit in the capture-app repo.

## Decisions reserved for the owner (costs / accounts)
1. **AWS account**: current credentials are IAM user `amdchallenge-dev` in account
   `339712712127` — is that the account Pronatura infra should live in?
2. **Instance size**: ~US$5/mo (1 GB, tight for pandas/pyarrow) vs ~US$10/mo (2 GB, recommended).
3. **Domain**: which domain/subdomain for the console; register one (~US$13/yr) or delegate an
   existing zone?
4. **Store accounts**: pay Play Console US$25 / create a Huawei developer account, or stay on
   sideload + closed distribution?
5. `terraform apply` itself (starts billing).

## Workstreams (each executed by a subagent)
| # | Stream | Owns (files) |
|---|--------|--------------|
| 1 | Terraform infra + backups + alarms + runbook | `infra/**`, `scripts/**`, `docs/RUNBOOK.md` |
| 2 | App/network security hardening | `console_auth.py`, `console_config.py`, `Caddyfile`, `docker-compose.yml`, new `tests/test_login_throttle.py` |
| 3 | CI/CD + test suite health | `.github/**`, `pytest.ini`, `requirements-dev.txt`, existing `tests/**` |
| 4 | Legal / privacy docs (Spanish) | `docs/legal/**` |
| 5 | Store readiness audit | `../capture-app/STORE_READINESS.md` (read-only otherwise) |
