"""Shared DSN resolution + safety guard for the db-marked integration tests.

Two ways to run them (see docs/INTEGRATION_TESTS.md):
  * against the DEV Supabase project — the historical way: the DSN comes from
    ../supabase-backend/.env or ../Planning/supabase/.env (or env DATABASE_URL)
    and MUST contain the dev project ref;
  * against a LOCAL ephemeral Postgres — scripts/integration_db.sh sets
    INTEGRATION_DB_OK=1 and a DATABASE_URL that points at localhost/a unix
    socket. Anything that is neither local nor the dev ref is refused, so the
    prod refusal is never weakened.
"""
from __future__ import annotations

import os
import pathlib

import pytest

BASE = pathlib.Path(__file__).resolve().parent.parent
DEV_REF = "pxxqumcvkoltbjubyvod"
_ENV_CANDIDATES = (BASE.parent / "supabase-backend" / ".env",
                   BASE.parent / "Planning" / "supabase" / ".env")


def _is_local(dsn: str) -> bool:
    return ("@localhost" in dsn or "@127.0.0.1" in dsn or "@[::1]" in dsn
            or "host=/" in dsn or "host=localhost" in dsn or "host=127.0.0.1" in dsn)


def _from_env_files() -> str | None:
    for envf in _ENV_CANDIDATES:
        if not envf.exists():
            continue
        for line in envf.read_text(encoding="utf-8").splitlines():
            if line.strip().startswith("DATABASE_URL="):
                return line.split("=", 1)[1].strip().strip("'").strip('"')
    return None


def require_db() -> str:
    """Skip the module without a usable DSN; refuse anything that is neither the
    local test DB (explicit opt-in) nor the DEV project. Exports DATABASE_URL so
    form_builder._dsn() picks it up."""
    env_dsn = os.environ.get("DATABASE_URL")
    if os.environ.get("INTEGRATION_DB_OK") == "1" and env_dsn:
        assert _is_local(env_dsn), (
            "INTEGRATION_DB_OK=1 pero DATABASE_URL no es local — me niego a correr")
        return env_dsn
    dsn = _from_env_files() or env_dsn
    if not dsn:
        pytest.skip("sin DSN de DEV ni BD de integración local — prueba de BD omitida",
                    allow_module_level=True)
    assert DEV_REF in dsn, "el DSN no es el proyecto DEV — me niego a correr contra otra base"
    os.environ["DATABASE_URL"] = dsn
    return dsn
