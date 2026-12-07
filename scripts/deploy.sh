#!/usr/bin/env bash
# Server-side deploy/update — what CI (and a human) runs over SSH as `deploy`:
#   ssh deploy@<ip> /opt/console/app/scripts/deploy.sh      # update
#   REPO_URL=... APP_DIR=... ./deploy.sh                    # overridable for tests
#
# Idempotent: clones on first run, otherwise hard-resets to origin/main (the
# checkout is a deploy artifact, not a workspace — local edits are expected to
# be lost; the 2026-07 VPS kept an uncommitted compose edit and that bit us).
set -euo pipefail

REPO_URL="${REPO_URL:-https://github.com/PronaturaNoroeste/catalog-review-app.git}"
APP_DIR="${APP_DIR:-/opt/console/app}"
DEPLOY_ENV="${DEPLOY_ENV:-/opt/console/deploy.env}"
BRANCH="${BRANCH:-main}"

die() { echo "deploy: $*" >&2; exit 1; }

# CONSOLE_DOMAIN is required by docker-compose interpolation (Caddy's vhost).
if [ -f "$DEPLOY_ENV" ]; then
  set -a
  # shellcheck disable=SC1090
  . "$DEPLOY_ENV"
  set +a
fi
[ -n "${CONSOLE_DOMAIN:-}" ] || die "CONSOLE_DOMAIN not set (expected in $DEPLOY_ENV)"

if [ ! -d "$APP_DIR/.git" ]; then
  echo "deploy: first run — cloning $REPO_URL"
  git clone --branch "$BRANCH" "$REPO_URL" "$APP_DIR"
fi
cd "$APP_DIR"

[ -f .env ] || die "no $APP_DIR/.env — create it from .env.example with the PROD secrets first"

git fetch origin "$BRANCH"
echo "deploy: $(git rev-parse --short HEAD) → $(git rev-parse --short "origin/$BRANCH")"
git reset --hard "origin/$BRANCH"

docker compose up -d --build console caddy

# Old images pile up on a 60 GB disk; prune only dangling layers.
docker image prune -f >/dev/null

echo "deploy: waiting for the console healthcheck…"
for _ in $(seq 1 30); do
  STATUS="$(docker inspect --format '{{.State.Health.Status}}' "$(docker compose ps -q console)" 2>/dev/null || echo starting)"
  [ "$STATUS" = healthy ] && { echo "deploy: OK — console healthy at https://$CONSOLE_DOMAIN"; exit 0; }
  sleep 5
done
echo "deploy: console did NOT turn healthy in 150 s — check: docker compose logs console" >&2
exit 1
