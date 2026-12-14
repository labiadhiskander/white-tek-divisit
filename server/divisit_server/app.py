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

    @app.exception_handler(_Fail)
    async def _fail_handler(_: Request, exc: _Fail):
        return JSONResponse({"error": exc.error}, status_code=exc.status)

    @app.get("/api/v1/hello")
    def hello() -> dict[str, Any]:
        return {"app": "divisit", "protocol": PROTOCOL_VERSION, "host_id": store.meta("host_id"),
                "host_name": store.meta("host_name"), "pairing_open": store.pairing() is not None, "server": __version__}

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

    return app


app = None
if os.environ.get("DIVISIT_AUTOCREATE", "1") == "1":
    app = create_app()
