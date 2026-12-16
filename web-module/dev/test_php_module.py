"""Tests du module PHP : même protocole que le serveur Python (comptes, synchro, fichiers).
Lancement : DIVISIT_PHP_URL=http://127.0.0.1:8080/divisit pytest dev/test_php_module.py"""
import base64
import hashlib
import json
import os
import time

import httpx
import pytest

from divisit_server import crypto as c

BASE = os.environ.get("DIVISIT_PHP_URL", "http://127.0.0.1:8080/divisit")
PREFIX = httpx.URL(BASE).path.rstrip("/")
SETUP = os.environ.get("DIVISIT_SETUP_CODE", "code-installation-de-test-1234")


class Dev:
    def __init__(self, http, device_id, key):
        self.http, self.device_id, self.key = http, device_id, key

    def call(self, route, payload: bytes, params=None):
        ts = int(time.time() * 1000)
        path = f"{PREFIX}/api/v1/{route}"
        body = c.seal(self.key, payload, c.aad("req", path, self.device_id, ts))
        r = self.http.post(f"{BASE}/api/v1/{route}", content=body, params=params, headers={"x-dv-device": self.device_id, "x-dv-time": str(ts)})
        if r.status_code != 200:
            return r.status_code, r.json(), r
        return 200, c.open_sealed(self.key, r.content, c.aad("resp", path, self.device_id, ts)), r

    def j(self, route, obj):
        st, out, _ = self.call(route, json.dumps(obj).encode())
        return st, (json.loads(out) if st == 200 else out)


def login(http, device_id, username, password):
    k = c.new_private()
    pub = c.public_bytes(k)
    r = http.post(f"{BASE}/api/v1/login/start", json={"device_id": device_id, "device_name": device_id, "username": username, "client_pub": base64.b64encode(pub).decode()})
    assert r.status_code == 200, r.text
    m = r.json()
    hp = base64.b64decode(m["host_pub"])
    tr = c.transcript(pub, hp, device_id, m["host_id"])
    kc, ks = c.derive_keys(k, hp, "login", tr)
    r2 = http.post(f"{BASE}/api/v1/login/finish", json={"device_id": device_id, "sealed": base64.b64encode(c.seal(kc, json.dumps({"password": password}).encode(), b"login " + tr)).decode()})
    if r2.status_code != 200:
        return r2.status_code, r2.json(), None
    out = json.loads(c.open_sealed(kc, base64.b64decode(r2.json()["sealed"]), b"login-ok " + tr))
    return 200, out, Dev(http, device_id, ks)


def row(id_, version=1, **data):
    return {"id": id_, "type": data.pop("type", "room"), "parent_id": None, "project_id": "p1", "visit_id": None, "room_id": None,
            "lot_code": None, "ref": "", "title": data.get("name", ""), "status": "", "criticality": "", "sort_order": 0, "data": data,
            "created_at": 1, "updated_at": 1, "created_by": "", "device_id": "x", "version": version, "deleted": False}


@pytest.fixture(scope="module")
def http():
    with httpx.Client(timeout=30) as h:
        yield h


def test_full_flow(http):
    hello = http.get(f"{BASE}/api/v1/hello").json()
    assert hello["app"] == "divisit" and hello["setup_required"] is True
    assert http.post(f"{BASE}/api/v1/account/setup", json={"setup_code": "faux", "username": "chef", "password": "Un-mot-de-passe-solide-1"}).status_code == 403
    r = http.post(f"{BASE}/api/v1/account/setup", json={"setup_code": SETUP, "username": "Chef", "display_name": "Chef", "password": "Un-mot-de-passe-solide-1"})
    assert r.status_code == 200, r.text
    assert http.post(f"{BASE}/api/v1/account/setup", json={"setup_code": SETUP, "username": "x2", "password": "Un-mot-de-passe-solide-2"}).status_code == 409

    st, out, _ = login(http, "web-1", "chef", "mauvais-mot-de-passe")
    assert st == 401 and out["error"] == "bad_credentials"
    st, out, _ = login(http, "web-1", "personne", "mauvais-mot-de-passe")
    assert st == 401 and out["error"] == "bad_credentials"
    st, out, web = login(http, "web-1", "chef", "Un-mot-de-passe-solide-1")
    assert st == 200 and out["user"]["role"] == "admin"

    # Données : objet vide, décimal, accents conservés à l'identique.
    v = row("v1", type="visit", subject="Visite été", empty={}, lux=320.0, items=[])
    st, res = web.j("sync/push", {"changes": [{"row": v, "base_version": 0}]})
    assert st == 200 and res["results"][0]["accepted_version"] == 1, res
    st, res = web.j("sync/push", {"changes": [{"row": v, "base_version": 0}]})
    assert res["results"][0]["accepted_version"] == 1  # renvoi identique : idempotent
    st, res = web.j("sync/push", {"changes": [{"row": row("v1", type="visit", subject="Autre"), "base_version": 0}]})
    assert "conflict" in res["results"][0]
    st, res = web.j("sync/pull", {"since": 0})
    got = res["changes"][0]
    assert got["data"]["empty"] == {} and got["data"]["items"] == [] and got["data"]["subject"] == "Visite été"
    raw_pull = web.call("sync/pull", json.dumps({"since": 0}).encode())[1]
    assert b'"empty":{}' in raw_pull and b'"lux":320.0' in raw_pull

    # Fichiers
    data = os.urandom(5000)
    sha = hashlib.sha256(data).hexdigest()
    st, res = web.j("blobs/missing", {"hashes": [sha]})
    assert res["missing"] == [sha]
    st, out, _ = web.call(f"blobs/put/{sha}", data, params={"name": "photo.jpg"})
    assert st == 200
    st, out, resp = web.call(f"blobs/get/{sha}", b"")
    assert st == 200 and out == data and resp.headers["x-dv-name"] == "photo.jpg"
    st, out, _ = web.call(f"blobs/put/{'0' * 64}", data)
    assert st == 422

    # Rejeu refusé
    ts = int(time.time() * 1000)
    path = f"{PREFIX}/api/v1/ping"
    body = c.seal(web.key, b"{}", c.aad("req", path, "web-1", ts))
    h = {"x-dv-device": "web-1", "x-dv-time": str(ts)}
    assert http.post(f"{BASE}/api/v1/ping", content=body, headers=h).status_code == 200
    assert http.post(f"{BASE}/api/v1/ping", content=body, headers=h).json()["error"] == "replay"

    # Comptes
    st, res = web.j("account/admin", {"op": "create_user", "username": "tech", "display_name": "Technicien", "role": "technicien", "password": "Autre-mot-de-passe-42"})
    assert st == 200, res
    st, out, pc = login(http, "pc-1", "tech", "Autre-mot-de-passe-42")
    assert st == 200
    st, res = pc.j("sync/pull", {"since": 0})
    assert res["changes"][0]["id"] == "v1"
    assert pc.j("account/admin", {"op": "list_users"})[0] == 403
    users = web.j("account/admin", {"op": "list_users"})[1]["users"]
    uid = [u for u in users if u["username"] == "tech"][0]["id"]
    web.j("account/admin", {"op": "update_user", "user_id": uid, "disabled": True})
    assert pc.j("ping", {})[0] == 401
    me = web.j("account/me", {})[1]["user"]
    assert web.j("account/admin", {"op": "update_user", "user_id": me["id"], "role": "technicien"})[0] == 409

    # Changement de mot de passe : les autres sessions sont fermées.
    _, _, tab = login(http, "ipad-1", "chef", "Un-mot-de-passe-solide-1")
    st, res = web.j("account/password", {"old_password": "Un-mot-de-passe-solide-1", "new_password": "Nouveau-mot-de-passe-7"})
    assert st == 200, res
    assert web.j("ping", {})[0] == 200 and tab.j("ping", {})[0] == 401

    # Blocage après 5 erreurs
    for _ in range(5):
        login(http, "x", "chef", "mauvais-mot-de-passe")
    st, out, _ = login(http, "x", "chef", "Nouveau-mot-de-passe-7")
    assert st == 429 and out["error"] == "account_locked"


def test_data_and_config_not_served(http):
    assert http.get(f"{BASE}/data/divisit.sqlite").status_code == 403
    assert http.get(f"{BASE}/api/config.php").status_code == 403
