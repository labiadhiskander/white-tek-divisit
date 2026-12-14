import base64
import hashlib
import json
import time

import pytest
from fastapi.testclient import TestClient

from divisit_server import crypto as c
from divisit_server.app import create_app
from divisit_server.store import Store


class Client:
    """Client de test implémentant le protocole v1 (miroir du client Dart)."""

    def __init__(self, http: TestClient, device_id: str):
        self.http, self.device_id, self.key = http, device_id, None

    def pair(self, code: str, host_pub_expected: bytes | None = None):
        k = c.new_private()
        pub = c.public_bytes(k)
        r = self.http.post("/api/v1/pair/start", json={"device_id": self.device_id, "device_name": self.device_id, "client_pub": base64.b64encode(pub).decode()})
        assert r.status_code == 200, r.text
        m = r.json()
        host_pub = base64.b64decode(m["host_pub"])
        if host_pub_expected:
            assert host_pub == host_pub_expected
        tr = c.transcript(pub, host_pub, self.device_id, m["host_id"])
        kc, ks = c.derive_keys(k, host_pub, code, tr)
        ok = c.proof(kc, "host", tr) == base64.b64decode(m["proof"])
        r2 = self.http.post("/api/v1/pair/finish", json={"device_id": self.device_id, "proof": base64.b64encode(c.proof(kc, "client", tr)).decode()})
        if ok and r2.status_code == 200:
            self.key = ks
        return ok and r2.status_code == 200

    def call(self, path: str, payload: bytes, ts: int | None = None, raw: bytes | None = None, params=None):
        ts = ts or int(time.time() * 1000)
        body = raw if raw is not None else c.seal(self.key, payload, c.aad("req", path, self.device_id, ts))
        r = self.http.post(path, content=body, headers={"x-dv-device": self.device_id, "x-dv-time": str(ts)}, params=params)
        if r.status_code != 200:
            return r.status_code, r.json()
        return 200, c.open_sealed(self.key, r.content, c.aad("resp", path, self.device_id, ts))

    def j(self, path, obj):
        st, out = self.call(path, json.dumps(obj).encode())
        return st, (json.loads(out) if st == 200 else out)


def row(id_, version=1, **data):
    return {"id": id_, "type": data.pop("type", "room"), "parent_id": None, "project_id": "p1", "visit_id": None, "room_id": None,
            "lot_code": None, "ref": "", "title": data.get("name", ""), "status": "", "criticality": "", "sort_order": 0, "data": data,
            "created_at": 1, "updated_at": 1, "created_by": "", "device_id": "x", "version": version, "deleted": False}


@pytest.fixture()
def env(tmp_path):
    app = create_app(str(tmp_path))
    http = TestClient(app)
    store: Store = app.state.store
    return http, store


def open_pairing(store, role="full"):
    k = c.new_private()
    code = c.random_code()
    store.open_pairing(code, c.private_bytes(k), c.public_bytes(k), 300, role)
    return code, c.public_bytes(k)


def test_hello(env):
    http, _ = env
    assert http.get("/api/v1/hello").json()["app"] == "divisit"


def test_pairing_wrong_code_then_ok(env):
    http, store = env
    code, pub = open_pairing(store)
    bad = Client(http, "ipad")
    assert not bad.pair("000000" if code != "000000" else "111111")
    good = Client(http, "ipad")
    assert good.pair(code, pub)
    # usage unique
    other = Client(http, "iphone")
    with pytest.raises(AssertionError):
        other.pair(code)


def test_push_pull_conflict_blobs_replay_revoke(env):
    http, store = env
    code, _ = open_pairing(store)
    a = Client(http, "ipad")
    assert a.pair(code)
    code, _ = open_pairing(store)
    b = Client(http, "pc")
    assert b.pair(code)

    st, res = a.j("/api/v1/sync/push", {"changes": [{"row": row("r1", name="Local télécom"), "base_version": 0}]})
    assert st == 200 and res["results"][0]["accepted_version"] == 1
    st, res = b.j("/api/v1/sync/pull", {"since": 0})
    assert res["changes"][0]["data"]["name"] == "Local télécom"
    # même contenu : pas de doublon, pas de nouvelle séquence
    seq = store.max_seq()
    a.j("/api/v1/sync/push", {"changes": [{"row": row("r1", name="Local télécom"), "base_version": 0}]})
    assert store.max_seq() == seq
    # modification concurrente
    st, res = b.j("/api/v1/sync/push", {"changes": [{"row": row("r1", 2, name="PC"), "base_version": 1}]})
    assert res["results"][0]["accepted_version"] == 2
    st, res = a.j("/api/v1/sync/push", {"changes": [{"row": row("r1", 2, name="iPad"), "base_version": 1}]})
    assert res["results"][0]["conflict"]["data"]["name"] == "PC"
    # fichiers
    data = b"photo-bytes"
    sha = hashlib.sha256(data).hexdigest()
    st, res = a.j("/api/v1/blobs/missing", {"hashes": [sha]})
    assert res["missing"] == [sha]
    st, _ = a.call(f"/api/v1/blobs/put/{sha}", data, params={"name": "p.jpg"})
    assert st == 200
    st, _ = a.call(f"/api/v1/blobs/put/{'0' * 64}", data)
    assert st == 422
    st, got = b.call(f"/api/v1/blobs/get/{sha}", b"")
    assert got == data
    # rejeu refusé
    ts = int(time.time() * 1000)
    sealed = c.seal(a.key, b"{}", c.aad("req", "/api/v1/ping", "ipad", ts))
    assert a.call("/api/v1/ping", b"", ts=ts, raw=sealed)[0] == 200
    assert a.call("/api/v1/ping", b"", ts=ts, raw=sealed)[0] == 401
    # horodatage trop ancien
    assert a.call("/api/v1/ping", b"{}", ts=ts - 10 * 60 * 1000)[0] == 401
    # révocation
    store.revoke("ipad")
    assert a.j("/api/v1/ping", {})[0] == 401


def test_camera_role_limited(env):
    http, store = env
    code, _ = open_pairing(store, role="camera")
    cam = Client(http, "iphone")
    assert cam.pair(code)
    st, res = cam.j("/api/v1/sync/push", {"changes": [
        {"row": row("ph1", type="photo", caption="x"), "base_version": 0},
        {"row": row("v1", type="visit", subject="x"), "base_version": 0},
    ]})
    assert res["results"][0]["accepted_version"] == 1
    assert res["results"][1]["error"] == "forbidden_type"


def test_pull_paging(env):
    http, store = env
    code, _ = open_pairing(store)
    a = Client(http, "ipad")
    assert a.pair(code)
    a.j("/api/v1/sync/push", {"changes": [{"row": row(f"r{i}", name=str(i)), "base_version": 0} for i in range(25)]})
    st, res = a.j("/api/v1/sync/pull", {"since": 0, "limit": 10})
    assert len(res["changes"]) == 10 and res["more"] is True
    st, res2 = a.j("/api/v1/sync/pull", {"since": res["next"], "limit": 100})
    assert len(res2["changes"]) == 15 and res2["more"] is False
