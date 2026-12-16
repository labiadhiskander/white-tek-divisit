"""API FastAPI : même protocole que le serveur embarqué de l'application."""
from __future__ import annotations

import base64
import json
import os
from typing import Any, Callable

from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey
from fastapi import FastAPI, Request, Response
from fastapi.responses import JSONResponse

from . import PROTOCOL_VERSION, __version__
from . import crypto as c
from .accounts import ROLES, ROLE_LABELS, AccountError, Accounts, normalize_username, sync_role
from .store import Store, now_ms

CAMERA_TYPES = {"photo", "observation", "capture_target"}


class _Fail(Exception):
    def __init__(self, status: int, error: str):
        self.status, self.error = status, error


def create_app(data_dir: str | None = None) -> FastAPI:
    store = Store(data_dir or os.environ.get("DIVISIT_DATA", "./data"))
    app = FastAPI(title="WHITE-TEK DiVisit Sync Server", version=__version__,
                  description="Serveur de synchronisation facultatif (mode 3). Chiffrement applicatif AES-256-GCM.")
    app.state.store = store
    accounts = Accounts(store)
    app.state.accounts = accounts
    trust_proxy = os.environ.get("DIVISIT_TRUST_PROXY", "0") == "1"

    @app.exception_handler(_Fail)
    async def _fail_handler(_: Request, exc: _Fail):
        return JSONResponse({"error": exc.error}, status_code=exc.status)

    @app.exception_handler(AccountError)
    async def _account_handler(_: Request, exc: AccountError):
        return JSONResponse({"error": exc.error, "message": exc.message}, status_code=exc.status)

    @app.middleware("http")
    async def _security_headers(req: Request, call_next):
        resp = await call_next(req)
        h = resp.headers
        h.setdefault("X-Content-Type-Options", "nosniff")
        h.setdefault("X-Frame-Options", "DENY")
        h.setdefault("Referrer-Policy", "no-referrer")
        h.setdefault("Permissions-Policy", "camera=(self), geolocation=(self), microphone=()")
        h.setdefault("Cross-Origin-Opener-Policy", "same-origin")
        h.setdefault("Cross-Origin-Embedder-Policy", "require-corp")
        h.setdefault("Cross-Origin-Resource-Policy", "same-origin")
        if not req.url.path.startswith("/api/"):
            h.setdefault("Content-Security-Policy",
                         "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; "
                         "style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; "
                         "connect-src 'self'; media-src 'self' blob:; object-src 'none'; base-uri 'self'; "
                         "frame-ancestors 'none'; form-action 'self'")
            if req.url.path in ("/", "/index.html", "/flutter_service_worker.js", "/version.json"):
                h["Cache-Control"] = "no-cache"
        else:
            h.setdefault("Cache-Control", "no-store")
        return resp

    def _ip(req: Request) -> str:
        if trust_proxy:
            fwd = req.headers.get("x-forwarded-for", "")
            if fwd:
                return fwd.split(",")[0].strip()
        return req.client.host if req.client else "?"

    @app.get("/api/v1/hello")
    def hello() -> dict[str, Any]:
        return {"app": "divisit", "protocol": PROTOCOL_VERSION, "host_id": store.meta("host_id"),
                "host_name": store.meta("host_name"), "pairing_open": store.pairing() is not None, "server": __version__,
                "accounts": True, "setup_required": accounts.count() == 0}

    @app.post("/api/v1/pair/start")
    async def pair_start(req: Request):
        p = store.pairing()
        if p is None:
            raise _Fail(403, "pairing_closed")
        b = await req.json()
        device_id = b["device_id"]
        client_pub = base64.b64decode(b["client_pub"])
        host_id = store.meta("host_id")
        tr = c.transcript(client_pub, p["pub"], device_id, host_id)
        kc, ks = c.derive_keys(X25519PrivateKey.from_private_bytes(p["priv"]), client_pub, p["code"], tr)
        store.db.execute("INSERT OR REPLACE INTO pending_pairs VALUES(?,?,?,?,?,?,?)",
                         (device_id, kc, ks, tr, str(b.get("device_name", device_id)), p["role"], now_ms()))
        return {"host_id": host_id, "host_name": store.meta("host_name"),
                "host_pub": base64.b64encode(p["pub"]).decode(), "proof": base64.b64encode(c.proof(kc, "host", tr)).decode()}

    @app.post("/api/v1/pair/finish")
    async def pair_finish(req: Request):
        b = await req.json()
        device_id = b["device_id"]
        pend = store.db.execute("SELECT * FROM pending_pairs WHERE device_id=?", (device_id,)).fetchone()
        store.db.execute("DELETE FROM pending_pairs WHERE device_id=?", (device_id,))
        if store.pairing() is None or pend is None:
            raise _Fail(403, "pairing_closed")
        import hmac as _h
        if not _h.compare_digest(c.proof(pend["kc"], "client", pend["tr"]), base64.b64decode(b["proof"])):
            store.failed_attempt()
            store.audit(device_id, "pair_failed", pend["name"])
            raise _Fail(401, "bad_code")
        store.add_device(device_id, pend["name"], pend["role"], pend["ks"])
        store.close_pairing()
        store.audit(device_id, "pair", pend["name"])
        return {"ok": True, "role": pend["role"]}

    async def _auth(req: Request):
        device_id = req.headers.get("x-dv-device")
        try:
            ts = int(req.headers.get("x-dv-time", ""))
        except ValueError:
            raise _Fail(401, "unauthenticated")
        if not device_id:
            raise _Fail(401, "unauthenticated")
        if abs(now_ms() - ts) > c.MAX_SKEW_MS:
            raise _Fail(401, "clock_skew")
        dev = store.device(device_id)
        if dev is None or dev["revoked"] or dev["key"] is None:
            raise _Fail(401, "unknown_device")
        if dev["user_id"]:
            owner = accounts.by_id(dev["user_id"])
            if owner is None or owner["disabled"]:
                raise _Fail(401, "unknown_device")
        sealed = await req.body()
        if store.nonce_seen(f"{device_id}:{base64.b64encode(sealed[:12]).decode()}", 2 * c.MAX_SKEW_MS):
            raise _Fail(401, "replay")
        try:
            plain = c.open_sealed(dev["key"], sealed, c.aad("req", req.url.path, device_id, ts))
        except Exception:
            raise _Fail(401, "bad_signature")
        store.touch_device(device_id)
        return dev, ts, plain

    def _sealed(req: Request, dev, ts: int, plain: bytes, headers: dict | None = None) -> Response:
        return Response(c.seal(dev["key"], plain, c.aad("resp", req.url.path, dev["device_id"], ts)),
                        media_type="application/octet-stream", headers=headers)

    async def _secure(req: Request, handler: Callable[[Any, dict], dict]) -> Response:
        dev, ts, plain = await _auth(req)
        body = json.loads(plain) if plain else {}
        return _sealed(req, dev, ts, json.dumps(handler(dev, body), ensure_ascii=False).encode())

    @app.post("/api/v1/ping")
    async def ping(req: Request):
        return await _secure(req, lambda dev, b: {"host_time": now_ms(), "max_seq": store.max_seq()})

    def _push(dev, body: dict) -> dict:
        if dev["role"] == "read":
            raise _Fail(403, "read_only_device")
        results = []
        for ch in body.get("changes", []):
            row = ch["row"]
            if dev["role"] == "camera" and row.get("type") not in CAMERA_TYPES:
                results.append({"id": row["id"], "error": "forbidden_type"})
                continue
            v, conflict = store.accept_push(row, int(ch.get("base_version", 0)))
            results.append({"id": row["id"], "accepted_version": v} if v is not None else {"id": row["id"], "conflict": conflict})
        store.audit(dev["device_id"], "push", str(len(results)))
        return {"results": results, "max_seq": store.max_seq()}

    @app.post("/api/v1/sync/push")
    async def push(req: Request):
        return await _secure(req, _push)

    def _pull(dev, body: dict) -> dict:
        since = int(body.get("since", 0))
        limit = max(1, min(500, int(body.get("limit", 200))))
        rows = store.changes_since(since, limit + 1)
        batch = rows[:limit]
        return {"changes": batch, "next": batch[-1]["seq"] if batch else since, "more": len(rows) > limit}

    @app.post("/api/v1/sync/pull")
    async def pull(req: Request):
        return await _secure(req, _pull)

    @app.post("/api/v1/blobs/missing")
    async def missing(req: Request):
        return await _secure(req, lambda dev, b: {"missing": [h for h in b.get("hashes", []) if not store.has_blob(h)]})

    @app.post("/api/v1/blobs/put/{sha}")
    async def blob_put(sha: str, req: Request, name: str = "file.bin"):
        dev, ts, plain = await _auth(req)
        if dev["role"] == "read":
            raise _Fail(403, "read_only_device")
        try:
            store.put_blob(sha, plain, name)
        except ValueError:
            raise _Fail(422, "integrity")
        return _sealed(req, dev, ts, b'{"ok":true}')

    @app.post("/api/v1/blobs/get/{sha}")
    async def blob_get(sha: str, req: Request):
        dev, ts, _ = await _auth(req)
        got = store.get_blob(sha)
        if got is None:
            raise _Fail(404, "not_found")
        data, name = got
        from urllib.parse import quote
        return _sealed(req, dev, ts, data, headers={"x-dv-name": quote(name)})

    # ------------------------------------------------------------ comptes
    @app.post("/api/v1/account/setup")
    async def account_setup(req: Request):
        """Création du premier compte administrateur, protégée par le code d'installation."""
        expected = os.environ.get("DIVISIT_SETUP_CODE", "")
        if accounts.count() > 0:
            raise _Fail(409, "already_setup")
        ip = _ip(req)
        if accounts._ip_blocked(ip):
            raise _Fail(429, "too_many_attempts")
        b = await req.json()
        import hmac as _h
        if len(expected) < 12 or not _h.compare_digest(str(b.get("setup_code", "")).encode(), expected.encode()):
            accounts._ip_fail(ip)
            store.audit("", "setup_failed", ip)
            raise AccountError(403, "bad_setup_code", "Code d'installation incorrect (variable DIVISIT_SETUP_CODE du serveur, 12 caractères minimum).")
        u = accounts.create(b.get("username", ""), b.get("display_name", ""), "admin", b.get("password", ""))
        return {"ok": True, "user": u}

    @app.post("/api/v1/login/start")
    async def login_start(req: Request):
        b = await req.json()
        device_id = str(b["device_id"])[:100]
        client_pub = base64.b64decode(b["client_pub"])
        if len(client_pub) != 32:
            raise _Fail(400, "bad_key")
        k = c.new_private()
        host_pub = c.public_bytes(k)
        host_id = store.meta("host_id")
        tr = c.transcript(client_pub, host_pub, device_id, host_id)
        kc, ks = c.derive_keys(k, client_pub, "login", tr)
        store.db.execute("DELETE FROM pending_logins WHERE created < ?", (now_ms() - 120_000,))
        store.db.execute("INSERT OR REPLACE INTO pending_logins VALUES(?,?,?,?,?,?,?)",
                         (device_id, kc, ks, tr, str(b.get("device_name", device_id))[:100], normalize_username(b.get("username", "")), now_ms()))
        return {"host_id": host_id, "host_name": store.meta("host_name"), "host_pub": base64.b64encode(host_pub).decode()}

    @app.post("/api/v1/login/finish")
    async def login_finish(req: Request):
        b = await req.json()
        device_id = str(b["device_id"])[:100]
        pend = store.db.execute("SELECT * FROM pending_logins WHERE device_id=?", (device_id,)).fetchone()
        store.db.execute("DELETE FROM pending_logins WHERE device_id=?", (device_id,))
        if pend is None or pend["created"] < now_ms() - 120_000:
            raise _Fail(403, "login_expired")
        try:
            cred = json.loads(c.open_sealed(pend["kc"], base64.b64decode(b["sealed"]), b"login " + pend["tr"]))
        except Exception:
            raise _Fail(400, "bad_request")
        user = accounts.verify(pend["username"], str(cred.get("password", "")), _ip(req))
        store.add_device(device_id, pend["name"], sync_role(user["role"]), pend["ks"])
        store.db.execute("UPDATE devices SET user_id=? WHERE device_id=?", (user["id"], device_id))
        store.audit(device_id, "login", f"{user['username']} — {pend['name']} ip={_ip(req)}")
        out = json.dumps({"ok": True, "user": user}).encode()
        return {"sealed": base64.b64encode(c.seal(pend["kc"], out, b"login-ok " + pend["tr"])).decode()}

    def _owner(dev) -> dict:
        if not dev["user_id"]:
            raise _Fail(403, "no_account")
        u = accounts.by_id(dev["user_id"])
        if u is None:
            raise _Fail(401, "unknown_device")
        return u

    def _me(dev, body: dict) -> dict:
        return {"user": accounts.public(_owner(dev)), "roles": [{"code": r, "label": ROLE_LABELS[r]} for r in ROLES]}

    @app.post("/api/v1/account/me")
    async def account_me(req: Request):
        return await _secure(req, _me)

    def _password(dev, body: dict) -> dict:
        u = _owner(dev)
        accounts.verify(u["username"], str(body.get("old_password", "")), "device:" + dev["device_id"])
        accounts.set_password(u["id"], str(body.get("new_password", "")), by=u["id"], keep_device=dev["device_id"])
        return {"ok": True}

    @app.post("/api/v1/account/password")
    async def account_password(req: Request):
        return await _secure(req, _password)

    def _admin(dev, body: dict) -> dict:
        me = _owner(dev)
        if me["role"] != "admin" or me["disabled"]:
            raise _Fail(403, "admin_only")
        op = body.get("op")
        if op == "list_users":
            return {"users": accounts.list()}
        if op == "create_user":
            return {"user": accounts.create(body.get("username", ""), body.get("display_name", ""), body.get("role", "technicien"),
                                            body.get("password", ""), by=me["id"])}
        if op == "update_user":
            return {"user": accounts.update(body["user_id"], role=body.get("role"), display_name=body.get("display_name"),
                                            disabled=body.get("disabled"), by=me["id"])}
        if op == "reset_password":
            accounts.set_password(body["user_id"], body.get("password", ""), by=me["id"])
            return {"ok": True}
        if op == "list_devices":
            return {"devices": accounts.devices()}
        if op == "revoke_device":
            return {"ok": store.revoke(body["device_id"])}
        if op == "audit":
            rows = store.db.execute("SELECT ts, device, action, details FROM audit ORDER BY ts DESC LIMIT 300").fetchall()
            return {"audit": [dict(r) for r in rows]}
        raise _Fail(400, "unknown_op")

    @app.post("/api/v1/account/admin")
    async def account_admin(req: Request):
        return await _secure(req, _admin)

    # ------------------------------------------- version web (fichiers statiques)
    web_dir = os.environ.get("DIVISIT_WEB_DIR", "")
    if web_dir and os.path.isdir(web_dir):
        from fastapi.staticfiles import StaticFiles
        app.mount("/", StaticFiles(directory=web_dir, html=True), name="web")

    return app


app = None
if os.environ.get("DIVISIT_AUTOCREATE", "1") == "1":
    app = create_app()
