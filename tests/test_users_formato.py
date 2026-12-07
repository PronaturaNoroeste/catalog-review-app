"""Dev-only round-trip for the R4 formato-assignment data layer (users_admin).

Locates the DEV DSN (Planning/supabase/.env on Windows, or
../supabase-backend/.env on WSL), refuses to run against anything else, creates
a throwaway formato + usuario, and asserts formato_origen_id round-trips and is
cleared when the role changes away from TECNICO. Audit rows in cambio_catalogo
are left behind by design. Run from the repo root:

    PYTHONIOENCODING=utf-8 python tests/test_users_formato.py
"""
import pathlib
import sys
import uuid

BASE = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE))

import pytest                             # noqa: E402
pytestmark = pytest.mark.db               # DSN de DEV o BD efímera local (ver pytest.ini)
from _db_guard import require_db          # noqa: E402
require_db()

from form_builder import _q, _exec         # noqa: E402
import users_admin as ua                   # noqa: E402

UID = str(uuid.uuid4())
FID = str(uuid.uuid4())
EMAIL = f"zztest_r4_{UID[:8]}@example.test"


def cleanup():
    _exec("DELETE FROM usuario WHERE id=%s", (UID,))
    _exec("DELETE FROM formulario WHERE formato_origen_id=%s", (FID,))
    _exec("DELETE FROM cat_formato_origen WHERE id=%s", (FID,))


cleanup()
_exec("INSERT INTO cat_formato_origen (id, codigo, nombre, activo) "
      "VALUES (%s,%s,%s,true)", (FID, f"ZZ_R4_{UID[:8]}", "Throwaway R4 formato"))
# R-B: _formatos() lists only formatos with a PUBLISHED form — give ours one.
_exec("""INSERT INTO formulario (nombre, formato_origen_id, version, estado,
                                 definicion, constantes, created_by)
         VALUES (%s,%s,0.1,'publicado','{}'::jsonb,'{}'::jsonb,'test')""",
      ("ZZ Test R4 form", FID))
try:
    # 1. create a TECNICO with a formato assignment → persists
    ua.create_usuario(UID, "ZZ Test R4", EMAIL, "TECNICO", None, None, formato_origen_id=FID)
    row = _q("SELECT rol::text AS rol, formato_origen_id::text AS f FROM usuario WHERE id=%s",
             (UID,))[0]
    assert row["rol"] == "TECNICO" and row["f"] == FID

    # 2. list_usuarios surfaces the formato id + name
    me = next(r for r in ua.list_usuarios() if r["id"] == UID)
    assert me["formato_origen_id"] == FID and me["formato"] == "Throwaway R4 formato"

    # 3. _formatos includes our active throwaway formato
    assert any(f["id"] == FID for f in ua._formatos())

    # 4. set_rol away from TECNICO clears the formato (kept only for TECNICO)
    ua.set_rol(UID, "ADMINISTRADOR", None, formato_origen_id=None)
    assert _q("SELECT formato_origen_id FROM usuario WHERE id=%s",
              (UID,))[0]["formato_origen_id"] is None

    # 5. set_rol back to TECNICO with a formato → set again
    ua.set_rol(UID, "TECNICO", None, formato_origen_id=FID)
    assert _q("SELECT formato_origen_id::text AS f FROM usuario WHERE id=%s",
              (UID,))[0]["f"] == FID

    print("TODOS LOS CHECKS PASAN")
finally:
    cleanup()


def test_db_module_ran():
    """Marcador para pytest: la prueba real es el cuerpo del módulo, que ya corrió
    (con asserts) al importar; este test solo hace visible el PASSED en el reporte."""
