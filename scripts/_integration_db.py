"""Integration-test harness: ephemeral Postgres + schema + the full pytest suite.

Invoked by scripts/integration_db.sh (which prepares a venv). Two modes:
  * default — boots a throwaway local Postgres via `pgserver` (pip wheel, PG 16,
    unix socket, no Docker/root needed) in a temp dir, deleted afterwards;
  * INTEGRATION_DSN set (CI) — uses that server instead (e.g. a postgres:17
    service container) and resets its `public` schema first.

Schema: tests/integration/00_shim.sql + 10_schema.sql + 20_seed.sql — a DERIVED
schema (see 10_schema.sql header). If/when the real migrations repo is available,
set MIGRATIONS_DIR to its migrations/ folder to apply 00_shim + the real chain
instead (seeds still come from 20_seed.sql).

The db-marked test files execute at import (script-style, by design), so the
whole suite is run un-filtered: unit tests run as tests, db files run at
collection, and any failure fails the run.
"""
from __future__ import annotations

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SQLDIR = ROOT / "tests" / "integration"


def _apply_sql(dsn: str, files: list[pathlib.Path]) -> None:
    import psycopg2
    conn = psycopg2.connect(dsn)
    conn.autocommit = True
    with conn.cursor() as cur:
        for f in files:
            sys.stderr.write(f"[integration] applying {f.name}\n")
            cur.execute(f.read_text(encoding="utf-8"))
    conn.close()


def _schema_files() -> list[pathlib.Path]:
    mig = os.environ.get("MIGRATIONS_DIR")
    if mig:
        chain = sorted(pathlib.Path(mig).glob("*.sql"))
        if not chain:
            sys.exit(f"MIGRATIONS_DIR={mig} contains no .sql files")
        return [SQLDIR / "00_shim.sql", *chain, SQLDIR / "20_seed.sql"]
    return [SQLDIR / "00_shim.sql", SQLDIR / "10_schema.sql", SQLDIR / "20_seed.sql"]


def main() -> int:
    extra = sys.argv[1:]  # forwarded to pytest
    ci_dsn = os.environ.get("INTEGRATION_DSN")
    tmp = None
    server = None
    try:
        if ci_dsn:
            dsn = ci_dsn
            _apply_sql(dsn, [])  # connectivity check
            import psycopg2
            conn = psycopg2.connect(dsn)
            conn.autocommit = True
            with conn.cursor() as cur:
                cur.execute("DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;")
            conn.close()
        else:
            import pgserver
            tmp = tempfile.mkdtemp(prefix="pnd-itest-pg-")
            server = pgserver.get_server(tmp)
            dsn = server.get_uri()
        if "sslmode=" not in dsn:
            dsn += ("&" if "?" in dsn else "?") + "sslmode=disable"

        _apply_sql(dsn, _schema_files())

        env = {**os.environ,
               "DATABASE_URL": dsn,
               "INTEGRATION_DB_OK": "1",
               # console_config values some modules import; never used to call out.
               "SUPABASE_URL": os.environ.get("SUPABASE_URL", "http://localhost:9999"),
               "SUPABASE_ANON_KEY": os.environ.get("SUPABASE_ANON_KEY", "test-anon-key"),
               }
        cmd = [sys.executable, "-m", "pytest", "tests/", "-v", *extra]
        sys.stderr.write(f"[integration] running: {' '.join(cmd)}\n")
        return subprocess.call(cmd, cwd=ROOT, env=env)
    finally:
        if server is not None:
            server.cleanup()
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
