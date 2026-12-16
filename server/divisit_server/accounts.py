"""Comptes utilisateurs du serveur DiVisit : identifiant + mot de passe.

- Mots de passe hachés avec Argon2id (jamais stockés ni journalisés en clair).
- Connexion d'un appareil (navigateur, PC, iPad) : échange de clés X25519 puis envoi du
  mot de passe chiffré AES-256-GCM (en plus de HTTPS). En cas de succès, l'appareil reçoit
  une clé de session propre, utilisée ensuite par le protocole de synchronisation v1.
- Limitation des tentatives par compte et par adresse IP.
"""
from __future__ import annotations

import re
import secrets
import uuid

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

from .store import Store, now_ms

ROLES = ("admin", "ingenieur", "technicien", "verificateur", "approbateur", "lecteur")
ROLE_LABELS = {
    "admin": "Administrateur", "ingenieur": "Ingénieur", "technicien": "Technicien",
    "verificateur": "Vérificateur", "approbateur": "Approbateur", "lecteur": "Lecteur",
}
MIN_PASSWORD = 12
USER_RE = re.compile(r"^[a-z0-9][a-z0-9._@-]{2,63}$")
_COMMON = {"password1234", "motdepasse12", "azertyuiop12", "123456789012", "qwertyuiop12", "administrateur"}

USER_MAX_FAILS = 5          # puis blocage progressif du compte
IP_MAX_FAILS = 20           # par fenêtre
IP_WINDOW_MS = 15 * 60 * 1000

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY, username TEXT UNIQUE NOT NULL, display_name TEXT NOT NULL, role TEXT NOT NULL,
  pw_hash TEXT NOT NULL, created INTEGER, updated INTEGER, disabled INTEGER DEFAULT 0,
  failed INTEGER DEFAULT 0, locked_until INTEGER DEFAULT 0, last_login INTEGER DEFAULT 0
);
CREATE TABLE IF NOT EXISTS ip_failures (ip TEXT, ts INTEGER);
CREATE INDEX IF NOT EXISTS ix_ip_failures ON ip_failures(ip, ts);
CREATE TABLE IF NOT EXISTS pending_logins (
  device_id TEXT PRIMARY KEY, kc BLOB, ks BLOB, tr BLOB, name TEXT, username TEXT, created INTEGER
);
"""

_ph = PasswordHasher()  # Argon2id, paramètres recommandés par la bibliothèque (RFC 9106)
_DUMMY = _ph.hash(secrets.token_hex(16))


class AccountError(Exception):
    def __init__(self, status: int, error: str, message: str = ""):
        super().__init__(error)
        self.status, self.error, self.message = status, error, message


def normalize_username(u: str) -> str:
    return (u or "").strip().lower()


def check_password(password: str, username: str = "") -> str | None:
    if len(password) < MIN_PASSWORD:
        return f"Le mot de passe doit comporter au moins {MIN_PASSWORD} caractères."
    if len(password) > 256:
        return "Mot de passe trop long."
    if username and username.split("@")[0] in password.lower():
        return "Le mot de passe ne doit pas contenir l'identifiant."
    if password.lower() in _COMMON or len(set(password)) < 5:
        return "Mot de passe trop simple."
    return None


def sync_role(role: str) -> str:
    return "read" if role == "lecteur" else "full"


class Accounts:
    def __init__(self, store: Store):
        self.store = store
        self.db = store.db
        self.db.executescript(SCHEMA)
        cols = {r["name"] for r in self.db.execute("PRAGMA table_info(devices)").fetchall()}
        if "user_id" not in cols:
            self.db.execute("ALTER TABLE devices ADD COLUMN user_id TEXT")

    # ----------------------------------------------------------- lecture
    def count(self) -> int:
        return self.db.execute("SELECT COUNT(*) FROM users").fetchone()[0]

    def by_username(self, username: str):
        return self.db.execute("SELECT * FROM users WHERE username=?", (normalize_username(username),)).fetchone()

    def by_id(self, user_id: str):
        return self.db.execute("SELECT * FROM users WHERE id=?", (user_id,)).fetchone()

    @staticmethod
    def public(u) -> dict:
        return {"id": u["id"], "username": u["username"], "display_name": u["display_name"], "role": u["role"],
                "role_label": ROLE_LABELS.get(u["role"], u["role"]), "disabled": bool(u["disabled"]),
                "created": u["created"], "last_login": u["last_login"]}

    def list(self) -> list[dict]:
        return [self.public(u) for u in self.db.execute("SELECT * FROM users ORDER BY display_name").fetchall()]

    # ---------------------------------------------------------- écriture
    def create(self, username: str, display_name: str, role: str, password: str, by: str = "") -> dict:
        username = normalize_username(username)
        if not USER_RE.match(username):
            raise AccountError(422, "bad_username", "Identifiant : 3 à 64 caractères (lettres minuscules, chiffres, . _ - @).")
        if role not in ROLES:
            raise AccountError(422, "bad_role", "Rôle inconnu.")
        err = check_password(password, username)
        if err:
            raise AccountError(422, "weak_password", err)
        if self.by_username(username) is not None:
            raise AccountError(409, "username_taken", "Cet identifiant existe déjà.")
        uid = f"usr-{uuid.uuid4()}"
        t = now_ms()
        self.db.execute("INSERT INTO users(id,username,display_name,role,pw_hash,created,updated) VALUES(?,?,?,?,?,?,?)",
                        (uid, username, (display_name or username).strip()[:80], role, _ph.hash(password), t, t))
        self.store.audit(by or uid, "user_create", f"{username} ({role})")
        return self.public(self.by_id(uid))

    def update(self, user_id: str, *, role: str | None = None, display_name: str | None = None,
               disabled: bool | None = None, by: str = "") -> dict:
        u = self.by_id(user_id)
        if u is None:
            raise AccountError(404, "not_found", "Compte inconnu.")
        if role is not None and role not in ROLES:
            raise AccountError(422, "bad_role", "Rôle inconnu.")
        new_role = role or u["role"]
        new_disabled = u["disabled"] if disabled is None else int(disabled)
        if u["role"] == "admin" and (new_role != "admin" or new_disabled) and self._active_admins() <= 1:
            raise AccountError(409, "last_admin", "Impossible : c'est le dernier administrateur actif.")
        self.db.execute("UPDATE users SET role=?, display_name=?, disabled=?, updated=? WHERE id=?",
                        (new_role, (display_name or u["display_name"]).strip()[:80], new_disabled, now_ms(), user_id))
        if new_disabled:
            self.revoke_devices(user_id)
        else:
            self.db.execute("UPDATE devices SET role=? WHERE user_id=? AND revoked=0", (sync_role(new_role), user_id))
        self.store.audit(by, "user_update", f"{u['username']} role={new_role} disabled={new_disabled}")
        return self.public(self.by_id(user_id))

    def _active_admins(self) -> int:
        return self.db.execute("SELECT COUNT(*) FROM users WHERE role='admin' AND disabled=0").fetchone()[0]

    def set_password(self, user_id: str, password: str, by: str = "", keep_device: str | None = None) -> None:
        u = self.by_id(user_id)
        if u is None:
            raise AccountError(404, "not_found", "Compte inconnu.")
        err = check_password(password, u["username"])
        if err:
            raise AccountError(422, "weak_password", err)
        self.db.execute("UPDATE users SET pw_hash=?, failed=0, locked_until=0, updated=? WHERE id=?",
                        (_ph.hash(password), now_ms(), user_id))
        # Toutes les autres sessions du compte sont fermées.
        self.revoke_devices(user_id, except_device=keep_device)
        self.store.audit(by or user_id, "user_password", u["username"])

    def revoke_devices(self, user_id: str, except_device: str | None = None) -> None:
        self.db.execute("UPDATE devices SET revoked=1, key=NULL WHERE user_id=? AND device_id IS NOT ?", (user_id, except_device))

    def devices(self) -> list[dict]:
        rows = self.db.execute(
            "SELECT d.device_id, d.name, d.role, d.paired_at, d.last_seen, d.revoked, u.username, u.display_name "
            "FROM devices d LEFT JOIN users u ON u.id = d.user_id ORDER BY d.last_seen DESC").fetchall()
        return [dict(r) for r in rows]

    # ------------------------------------------------------ authentification
    def _ip_blocked(self, ip: str) -> bool:
        self.db.execute("DELETE FROM ip_failures WHERE ts < ?", (now_ms() - IP_WINDOW_MS,))
        return self.db.execute("SELECT COUNT(*) FROM ip_failures WHERE ip=?", (ip,)).fetchone()[0] >= IP_MAX_FAILS

    def _ip_fail(self, ip: str) -> None:
        self.db.execute("INSERT INTO ip_failures VALUES(?,?)", (ip, now_ms()))

    def verify(self, username: str, password: str, ip: str) -> dict:
        """Vérifie identifiant + mot de passe ; message identique que le compte existe ou non."""
        if self._ip_blocked(ip):
            raise AccountError(429, "too_many_attempts", "Trop de tentatives depuis cette adresse. Réessayez plus tard.")
        u = self.by_username(username)
        if u is None:
            try:
                _ph.verify(_DUMMY, password)  # temps de réponse comparable
            except (VerificationError, InvalidHashError):
                pass
            self._ip_fail(ip)
            self.store.audit("", "login_failed", f"{normalize_username(username)[:64]} ip={ip}")
            raise AccountError(401, "bad_credentials", "Identifiant ou mot de passe incorrect.")
        if u["locked_until"] > now_ms():
            wait = (u["locked_until"] - now_ms()) // 1000 + 1
            raise AccountError(429, "account_locked", f"Compte temporairement bloqué ({wait} s) après plusieurs erreurs.")
        try:
            _ph.verify(u["pw_hash"], password)
        except (VerifyMismatchError, VerificationError, InvalidHashError):
            failed = u["failed"] + 1
            locked = now_ms() + 60_000 * 2 ** min(failed - USER_MAX_FAILS, 6) if failed >= USER_MAX_FAILS else 0
            self.db.execute("UPDATE users SET failed=?, locked_until=? WHERE id=?", (failed, locked, u["id"]))
            self._ip_fail(ip)
            self.store.audit(u["id"], "login_failed", f"{u['username']} essai {failed} ip={ip}")
            raise AccountError(401, "bad_credentials", "Identifiant ou mot de passe incorrect.")
        if u["disabled"]:
            raise AccountError(403, "account_disabled", "Ce compte est désactivé. Contactez l'administrateur.")
        if _ph.check_needs_rehash(u["pw_hash"]):
            self.db.execute("UPDATE users SET pw_hash=? WHERE id=?", (_ph.hash(password), u["id"]))
        self.db.execute("UPDATE users SET failed=0, locked_until=0, last_login=? WHERE id=?", (now_ms(), u["id"]))
        return self.public(self.by_id(u["id"]))
