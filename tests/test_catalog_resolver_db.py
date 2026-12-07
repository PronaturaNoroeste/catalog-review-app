"""Dev-only: catalog_resolver DB resolve/create/Desconocido/especie. Guarded DSN, cleans up."""
import pathlib, sys, uuid
BASE = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE))
import pytest                                           # noqa: E402
pytestmark = pytest.mark.db   # DSN de DEV o BD efímera local (ver pytest.ini)
from _db_guard import require_db                        # noqa: E402
require_db()
import streamlit as st                                  # noqa: E402
st.session_state = {"auth_nombre": "ZZ Import Test"}    # attribute _log
from form_builder import _q, _exec                      # noqa: E402
import catalog_resolver as R                            # noqa: E402

TAG = uuid.uuid4().hex[:8].upper()
NEW = f"ZZ Sitio {TAG}"
created = []
def cleanup():
    _exec("DELETE FROM cat_sitio_pesca WHERE nombre LIKE %s", (f"ZZ Sitio {TAG}%",))
    _exec("DELETE FROM cat_sitio_pesca WHERE nombre='Desconocido' AND id=ANY(%s::uuid[])", (created or [None],))
    _exec("DELETE FROM cat_especie WHERE nombre_comun LIKE %s", (f"ZZ Esp {TAG}%",))
try:
    # exact match on an existing row
    some = _q("SELECT nombre FROM cat_sitio_pesca WHERE es_aprobado LIMIT 1")
    if some:
        assert R.resolve_exact("cat_sitio_pesca", some[0]["nombre"]) is not None
    # create-or-resolve a brand new value → creates es_aprobado=false
    sid = R.resolve_or_create("cat_sitio_pesca", NEW)
    row = _q("SELECT nombre, es_aprobado FROM cat_sitio_pesca WHERE id=%s", (sid,))[0]
    assert row["nombre"] == NEW and row["es_aprobado"] is False
    assert R.resolve_or_create("cat_sitio_pesca", NEW) == sid          # idempotent
    # desconocido placeholder
    dsc = R.desconocido_id("cat_sitio_pesca"); created.append(dsc)
    assert R.desconocido_id("cat_sitio_pesca") == dsc                  # reused
    # especie pair: same común, different científico → two distinct ids (homonyms)
    a = R.resolve_or_create_especie(f"ZZ Esp {TAG}", "Genus alpha")
    b = R.resolve_or_create_especie(f"ZZ Esp {TAG}", "Genus beta")
    assert a != b
    assert R.resolve_especie(f"ZZ Esp {TAG}", "Genus alpha") == a
    print("TODOS LOS CHECKS PASAN")
finally:
    cleanup()


def test_db_module_ran():
    """Marcador para pytest: la prueba real es el cuerpo del módulo, que ya corrió
    (con asserts) al importar; este test solo hace visible el PASSED en el reporte."""
