"""
Console login gate (AppDashboardSpec/15 #3). Supabase Auth password grant + a
`rol` check: ADMINISTRADOR → all modes, ANALISTA → export only. The console keeps
its privileged DB connection for operations behind this gate (the decided
"login-gated service connection").

Bootstrap escape: if NO active ADMINISTRADOR exists yet *and* the deploy sets
CONSOLE_ALLOW_BOOTSTRAP=1, the console is open (initial setup) so you can create
the first admin — otherwise you'd lock yourself out before any admin exists. The
flag keeps a wiped/foreign DB from silently opening the console in prod.

Hardening (2026-12-07): failed logins and recovery e-mails are rate-limited
process-wide (console_throttle), and authed sessions expire after
CONSOLE_IDLE_TIMEOUT_MIN minutes of inactivity.
"""
from __future__ import annotations

import time

import requests
import streamlit as st

from form_builder import _q
from console_config import (SUPABASE_URL, SUPABASE_ANON_KEY,
                            CONSOLE_IDLE_TIMEOUT_MIN, CONSOLE_ALLOW_BOOTSTRAP)
from console_throttle import LOGIN_THROTTLE, RECOVER_THROTTLE, minutos

CONSOLE_ROLES = ("ADMINISTRADOR", "ANALISTA")


def _password_grant(email: str, password: str) -> dict:
    r = requests.post(f"{SUPABASE_URL}/auth/v1/token?grant_type=password",
                      headers={"apikey": SUPABASE_ANON_KEY, "Content-Type": "application/json"},
                      json={"email": email, "password": password}, timeout=20)
    if r.status_code >= 300:
        raise RuntimeError("Credenciales inválidas.")
    return r.json()


def _recover(email: str):
    """Ask Supabase to email a password-recovery code (OTP). Requires the "Reset
    Password" email template to include the code token {{ .Token }}."""
    r = requests.post(f"{SUPABASE_URL}/auth/v1/recover",
                      headers={"apikey": SUPABASE_ANON_KEY, "Content-Type": "application/json"},
                      json={"email": email}, timeout=20)
    if r.status_code >= 300:
        raise RuntimeError("No se pudo enviar el código. Verifica el correo e inténtalo de nuevo.")


def _reset_with_code(email: str, token: str, new_password: str):
    """Verify the emailed recovery code, then set the new password."""
    r = requests.post(f"{SUPABASE_URL}/auth/v1/verify",
                      headers={"apikey": SUPABASE_ANON_KEY, "Content-Type": "application/json"},
                      json={"type": "recovery", "email": email, "token": token}, timeout=20)
    if r.status_code >= 300:
        raise RuntimeError("Código inválido o expirado.")
    access = r.json().get("access_token")
    if not access:
        raise RuntimeError("No se pudo verificar el código.")
    r2 = requests.put(f"{SUPABASE_URL}/auth/v1/user",
                      headers={"apikey": SUPABASE_ANON_KEY, "Authorization": f"Bearer {access}",
                               "Content-Type": "application/json"},
                      json={"password": new_password}, timeout=20)
    if r2.status_code >= 300:
        raise RuntimeError("No se pudo actualizar la contraseña.")


def _profile_of(uid: str):
    """(rol, nombre, activo, region_id, region_nombre) for the auth user — NO activo
    filter, so a deactivated account is distinguishable from one that simply lacks a
    console role. All-None when there's no usuario row for this auth user."""
    rows = _q("""SELECT u.rol::text AS rol, u.nombre, u.activo,
                        u.region_id::text AS region_id, r.nombre AS region_nombre
                 FROM usuario u LEFT JOIN cat_region r ON r.id = u.region_id
                 WHERE u.id=%s""", (uid,))
    r = rows[0] if rows else None
    return ((r["rol"], r["nombre"], r["activo"], r["region_id"], r["region_nombre"])
            if r else (None, None, None, None, None))


def _admins_exist() -> bool:
    try:
        return _q("SELECT count(*) AS n FROM usuario WHERE rol='ADMINISTRADOR' AND activo")[0]["n"] > 0
    except Exception:  # noqa: BLE001
        return True   # fail safe: if we can't check, require a login


_AUTH_KEYS = ("auth_rol", "auth_nombre", "auth_uid", "auth_region",
              "auth_region_nombre", "auth_last_seen", "rec_sent")


def _expire_if_idle() -> bool:
    """True if the authed session just expired for inactivity (keys cleared).
    `require_login` runs on every script rerun (i.e. every user interaction),
    so `auth_last_seen` tracks real activity; 0 disables the timeout."""
    if not CONSOLE_IDLE_TIMEOUT_MIN:
        st.session_state["auth_last_seen"] = time.time()
        return False
    now = time.time()
    last = st.session_state.get("auth_last_seen")
    if last and now - last > CONSOLE_IDLE_TIMEOUT_MIN * 60:
        for k in _AUTH_KEYS:
            st.session_state.pop(k, None)
        st.session_state["auth_expired"] = True
        return True
    st.session_state["auth_last_seen"] = now
    return False


def require_login() -> tuple[str, str]:
    """Return (rol, nombre). Renders a login form and st.stop()s if not authed."""
    if st.session_state.get("auth_rol") and not _expire_if_idle():
        return st.session_state["auth_rol"], st.session_state.get("auth_nombre", "")

    if not _admins_exist():
        if not CONSOLE_ALLOW_BOOTSTRAP:
            st.error("No existe ningún administrador activo y el arranque inicial está "
                     "deshabilitado. Si esta es una instalación nueva, define "
                     "`CONSOLE_ALLOW_BOOTSTRAP=1` en el entorno del servidor para crear "
                     "el primer admin, y quítalo después.")
            st.stop()
        st.session_state["auth_rol"] = "ADMINISTRADOR"
        st.session_state["auth_nombre"] = "(configuración inicial)"
        st.warning("Sin administradores aún — consola abierta para crear el primer admin (👤 Usuarios).")
        return "ADMINISTRADOR", "(configuración inicial)"

    st.title("🔐 Consola de monitoreo")
    if st.session_state.pop("auth_expired", False):
        st.warning("Sesión expirada por inactividad. Vuelve a iniciar sesión.")
    st.caption("Inicia sesión con tu correo y contraseña.")
    with st.popover("❓ ¿Quién puede entrar?"):
        from users_admin import ROLES_MD
        st.markdown(ROLES_MD)
        st.caption("Si no tienes cuenta, pídesela a un administrador.")
    email = st.text_input("Correo", key="login_email")
    pw = st.text_input("Contraseña", key="login_pass", type="password")
    if st.button("Entrar", type="primary", disabled=not (email and pw), key="login_btn"):
        wait = LOGIN_THROTTLE.retry_after(email)
        if wait:
            st.error(f"Demasiados intentos fallidos. Inténtalo de nuevo en "
                     f"{minutos(wait)} min.")
            st.stop()
        try:
            data = _password_grant(email.strip(), pw)
            rol, nombre, activo, region_id, region_nombre = _profile_of(data["user"]["id"])
        except RuntimeError:
            LOGIN_THROTTLE.record(email)
            st.error("Correo o contraseña incorrectos.")
        except Exception as e:  # noqa: BLE001  (DB/network hiccup, not a credentials problem)
            st.error(f"No se pudo iniciar sesión: {e}")
        else:
            LOGIN_THROTTLE.clear(email)
            # Credentials were valid — be specific about why access is (or isn't) granted.
            if rol is None:
                st.error("Tu correo y contraseña son correctos, pero esta cuenta no tiene un perfil "
                         "en la consola. Contacta a un administrador.")
            elif not activo:
                st.error("Tu correo y contraseña son correctos, pero tu cuenta está **desactivada**. "
                         "Contacta a un administrador.")
            elif rol not in CONSOLE_ROLES:
                st.error(f"Tu correo y contraseña son correctos, pero esta cuenta (rol **{rol}**) no "
                         "tiene acceso a la consola. Pídele acceso a un administrador.")
            else:
                st.session_state["auth_rol"] = rol
                st.session_state["auth_nombre"] = nombre
                st.session_state["auth_uid"] = data["user"]["id"]   # scope per-user saved queries
                st.session_state["auth_region"] = region_id          # ANALISTA region scope (R-C)
                st.session_state["auth_region_nombre"] = region_nombre
                st.rerun()

    with st.expander("¿Olvidaste tu contraseña?"):
        st.caption("Te enviamos un código a tu correo para restablecerla.")
        rmail = st.text_input("Correo", key="rec_email")
        if st.button("Enviar código", key="rec_send", disabled=not rmail.strip()):
            wait = RECOVER_THROTTLE.retry_after(rmail)
            if wait:
                st.error(f"Demasiados envíos. Inténtalo de nuevo en {minutos(wait)} min.")
            else:
                RECOVER_THROTTLE.record(rmail)   # every send counts (anti e-mail-spam)
                try:
                    _recover(rmail.strip())
                    st.session_state["rec_sent"] = rmail.strip()
                    st.success("Si el correo existe, te enviamos un código. Revisa tu bandeja (y spam).")
                except Exception as e:  # noqa: BLE001
                    st.error(str(e))
        if st.session_state.get("rec_sent"):
            code = st.text_input("Código del correo", key="rec_code")
            npw = st.text_input("Nueva contraseña", type="password", key="rec_npw")
            if st.button("Cambiar contraseña", key="rec_apply",
                         disabled=not (code.strip() and npw)):
                try:
                    _reset_with_code(st.session_state["rec_sent"], code.strip(), npw)
                    st.session_state.pop("rec_sent", None)
                    st.success("Contraseña actualizada. Inicia sesión con la nueva.")
                except Exception as e:  # noqa: BLE001
                    st.error(str(e))
    st.stop()


def logout_button():
    # Plain button, no confirm: a stray click only costs a re-login, and the
    # popover confirm rendered unreadably on the Tide sidebar.
    if st.sidebar.button("🚪 Salir", key="console_logout", width="stretch"):
        for k in _AUTH_KEYS:   # includes rec_sent + auth_last_seen
            st.session_state.pop(k, None)
        st.rerun()
