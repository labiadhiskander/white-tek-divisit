"""Stockage du serveur : SQLite (mode WAL) + fichiers adressés par SHA-256."""
from __future__ import annotations

import hashlib
import json
import os
import sqlite3
import threading
import time
import uuid
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS entities (
  id TEXT PRIMARY KEY, type TEXT NOT NULL, row TEXT NOT NULL,
  version INTEGER NOT NULL, seq INTEGER NOT NULL, updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_entities_seq ON entities(seq);
CREATE TABLE IF NOT EXISTS devices (
  device_id TEXT PRIMARY KEY, name TEXT, role TEXT, key BLOB,
  paired_at INTEGER, last_seen INTEGER DEFAULT 0, revoked INTEGER DEFAULT 0
);
CREATE TABLE IF NOT EXISTS pairing (
  id INTEGER PRIMARY KEY CHECK (id = 1), code TEXT, priv BLOB, pub BLOB,
  expires INTEGER, role TEXT, attempts INTEGER DEFAULT 0
);
CREATE TABLE IF NOT EXISTS pending_pairs (
  device_id TEXT PRIMARY KEY, kc BLOB, ks BLOB, tr BLOB, name TEXT, role TEXT, created INTEGER
);
CREATE TABLE IF NOT EXISTS blobs (sha TEXT PRIMARY KEY, name TEXT, size INTEGER, created INTEGER);
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE IF NOT EXISTS audit (ts INTEGER, device TEXT, action TEXT, details TEXT);
CREATE TABLE IF NOT EXISTS seen_nonces (nonce TEXT PRIMARY KEY, ts INTEGER);
"""

CONTENT_KEYS = ("parent_id", "project_id", "visit_id", "room_id", "lot_code", "sort_order", "data", "deleted")


def now_ms() -> int:
    return int(time.time() * 1000)


def fingerprint(row: dict) -> dict:
    return {k: (bool(row.get(k)) if k == "deleted" else row.get(k)) for k in CONTENT_KEYS}


class Store:
    def __init__(self, data_dir: str | os.PathLike):
        self.dir = Path(data_dir)
        self.dir.mkdir(parents=True, exist_ok=True)
        (self.dir / "blobs").mkdir(exist_ok=True)
        self._lock = threading.RLock()
        self.db = sqlite3.connect(self.dir / "divisit_server.db", check_same_thread=False, isolation_level=None)
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.executescript(SCHEMA)
        if self.meta("host_id") is None:
            self.set_meta("host_id", f"srv-{uuid.uuid4()}")
            self.set_meta("host_name", "Serveur DiVisit")

    # ---------------------------------------------------------------- meta
    def meta(self, key: str) -> str | None:
        r = self.db.execute("SELECT value FROM meta WHERE key=?", (key,)).fetchone()
        return r["value"] if r else None

    def set_meta(self, key: str, value: str) -> None:
        self.db.execute("INSERT OR REPLACE INTO meta(key,value) VALUES(?,?)", (key, value))

    def audit(self, device: str, action: str, details: str = "") -> None:
        self.db.execute("INSERT INTO audit VALUES(?,?,?,?)", (now_ms(), device, action, details[:500]))

    # ------------------------------------------------------------- entités
    def max_seq(self) -> int:
        return self.db.execute("SELECT COALESCE(MAX(seq),0) FROM entities").fetchone()[0]

    def accept_push(self, row: dict, base_version: int) -> tuple[int | None, dict | None]:
        with self._lock:
            self.db.execute("BEGIN IMMEDIATE")
            try:
                cur = self.db.execute("SELECT row, version FROM entities WHERE id=?", (row["id"],)).fetchone()
                if cur is not None:
                    cur_row = json.loads(cur["row"])
                    if fingerprint(cur_row) == fingerprint(row):
                        self.db.execute("COMMIT")
                        return max(cur["version"], row["version"]), None
                    if cur["version"] != base_version:
                        self.db.execute("COMMIT")
                        return None, cur_row
                    version = row["version"] if row["version"] > cur["version"] else cur["version"] + 1
                else:
                    version = row["version"]
                row = dict(row, version=version)
                seq = self.max_seq() + 1
                self.db.execute(
                    "INSERT OR REPLACE INTO entities(id,type,row,version,seq,updated_at) VALUES(?,?,?,?,?,?)",
                    (row["id"], row["type"], json.dumps(row, ensure_ascii=False), version, seq, now_ms()),
                )
                self.db.execute("COMMIT")
                return version, None
            except Exception:
                self.db.execute("ROLLBACK")
                raise

    def changes_since(self, since: int, limit: int) -> list[dict]:
        rows = self.db.execute("SELECT row, seq FROM entities WHERE seq > ? ORDER BY seq LIMIT ?", (since, limit)).fetchall()
        return [dict(json.loads(r["row"]), seq=r["seq"]) for r in rows]

    # ------------------------------------------------------------- fichiers
    def _blob_path(self, sha: str) -> Path:
        return self.dir / "blobs" / sha[:2] / sha

    def has_blob(self, sha: str) -> bool:
        return self._blob_path(sha).exists()

    def put_blob(self, sha: str, data: bytes, name: str) -> None:
        if hashlib.sha256(data).hexdigest() != sha:
            raise ValueError("integrity")
        p = self._blob_path(sha)
        p.parent.mkdir(parents=True, exist_ok=True)
        if not p.exists():
            tmp = p.with_suffix(".part")
            tmp.write_bytes(data)
            os.replace(tmp, p)
        self.db.execute("INSERT OR REPLACE INTO blobs VALUES(?,?,?,?)", (sha, name, len(data), now_ms()))

    def get_blob(self, sha: str) -> tuple[bytes, str] | None:
        p = self._blob_path(sha)
        if not p.exists():
            return None
        r = self.db.execute("SELECT name FROM blobs WHERE sha=?", (sha,)).fetchone()
        return p.read_bytes(), (r["name"] if r else sha)

    # -------------------------------------------------------- appareils
    def device(self, device_id: str):
        return self.db.execute("SELECT * FROM devices WHERE device_id=?", (device_id,)).fetchone()

    def devices(self):
        return self.db.execute("SELECT device_id,name,role,paired_at,last_seen,revoked FROM devices ORDER BY paired_at").fetchall()

    def add_device(self, device_id: str, name: str, role: str, key: bytes) -> None:
        self.db.execute(
            "INSERT OR REPLACE INTO devices(device_id,name,role,key,paired_at,last_seen,revoked) VALUES(?,?,?,?,?,0,0)",
            (device_id, name, role, key, now_ms()),
        )

    def touch_device(self, device_id: str) -> None:
        self.db.execute("UPDATE devices SET last_seen=? WHERE device_id=?", (now_ms(), device_id))

    def revoke(self, device_id: str) -> bool:
        cur = self.db.execute("UPDATE devices SET revoked=1, key=NULL WHERE device_id=?", (device_id,))
        self.audit(device_id, "revoke")
        return cur.rowcount > 0

    def nonce_seen(self, nonce: str, max_age_ms: int) -> bool:
        with self._lock:
            self.db.execute("DELETE FROM seen_nonces WHERE ts < ?", (now_ms() - max_age_ms,))
            try:
                self.db.execute("INSERT INTO seen_nonces VALUES(?,?)", (nonce, now_ms()))
                return False
            except sqlite3.IntegrityError:
                return True

    # ------------------------------------------------------------ appairage
    def open_pairing(self, code: str, priv: bytes, pub: bytes, ttl_s: int, role: str) -> None:
        self.db.execute("DELETE FROM pairing")
        self.db.execute("DELETE FROM pending_pairs")
        self.db.execute("INSERT INTO pairing VALUES(1,?,?,?,?,?,0)", (code, priv, pub, now_ms() + ttl_s * 1000, role))

    def pairing(self):
        r = self.db.execute("SELECT * FROM pairing WHERE id=1").fetchone()
        if r is None or r["expires"] < now_ms():
            return None
        return r

    def close_pairing(self) -> None:
        self.db.execute("DELETE FROM pairing")

    def failed_attempt(self) -> None:
        self.db.execute("UPDATE pairing SET attempts = attempts + 1 WHERE id=1")
        self.db.execute("DELETE FROM pairing WHERE attempts >= 5")
