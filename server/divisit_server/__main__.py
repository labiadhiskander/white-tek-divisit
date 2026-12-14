"""Ligne de commande d'administration du serveur DiVisit.

    python -m divisit_server serve --host 127.0.0.1 --port 47820 --data ./data
    python -m divisit_server pair [--role full|camera|read] [--minutes 5] [--url https://srv:47820]
    python -m divisit_server devices
    python -m divisit_server revoke <device_id>
    python -m divisit_server rename "Serveur NAS bureau"
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import sys
from datetime import datetime

from . import crypto as c
from .store import Store


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="divisit_server", description="Serveur de synchronisation WHITE-TEK DiVisit")
    ap.add_argument("--data", default=os.environ.get("DIVISIT_DATA", "./data"), help="dossier de données")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("serve", help="démarrer le serveur")
    s.add_argument("--host", default="127.0.0.1", help="adresse d'écoute (127.0.0.1 par défaut : jamais exposé sans configuration)")
    s.add_argument("--port", type=int, default=47820)
    s.add_argument("--ssl-certfile")
    s.add_argument("--ssl-keyfile")
    p = sub.add_parser("pair", help="ouvrir une fenêtre d'appairage")
    p.add_argument("--role", choices=["full", "camera", "read"], default="full")
    p.add_argument("--minutes", type=int, default=5)
    p.add_argument("--url", default="", help="URL publique à inclure dans le QR code")
    sub.add_parser("devices", help="lister les appareils")
    r = sub.add_parser("revoke", help="révoquer un appareil")
    r.add_argument("device_id")
    n = sub.add_parser("rename", help="nommer le serveur")
    n.add_argument("name")
    a = ap.parse_args(argv)

    if a.cmd == "serve":
        os.environ["DIVISIT_DATA"] = a.data
        if a.host not in ("127.0.0.1", "localhost", "::1") and not (a.ssl_certfile and a.ssl_keyfile):
            print("ATTENTION : écoute hors boucle locale sans TLS. Les données restent chiffrées (AES-256-GCM), "
                  "mais placez le serveur derrière un pare-feu / VPN et activez TLS pour un accès distant.", file=sys.stderr)
        import uvicorn
        from .app import create_app
        uvicorn.run(create_app(a.data), host=a.host, port=a.port, ssl_certfile=a.ssl_certfile, ssl_keyfile=a.ssl_keyfile)
        return 0

    store = Store(a.data)
    if a.cmd == "pair":
        k = c.new_private()
        code = c.random_code()
        store.open_pairing(code, c.private_bytes(k), c.public_bytes(k), a.minutes * 60, a.role)
        payload = {"dv": 1, "u": a.url, "h": store.meta("host_id"), "k": base64.b64encode(c.public_bytes(k)).decode(), "c": code}
        print(f"Code d'appairage : {code}  (rôle {a.role}, valable {a.minutes} min, usage unique)")
        print("Contenu du QR code :")
        print(json.dumps(payload))
        try:
            import qrcode  # facultatif
            q = qrcode.QRCode()
            q.add_data(json.dumps(payload))
            q.print_ascii(invert=True)
        except ImportError:
            pass
    elif a.cmd == "devices":
        for d in store.devices():
            seen = datetime.fromtimestamp(d["last_seen"] / 1000).isoformat(timespec="minutes") if d["last_seen"] else "jamais"
            print(f"{d['device_id']}\t{d['name']}\t{d['role']}\t{'RÉVOQUÉ' if d['revoked'] else 'actif'}\tdernier accès : {seen}")
    elif a.cmd == "revoke":
        print("Révoqué." if store.revoke(a.device_id) else "Appareil inconnu.")
    elif a.cmd == "rename":
        store.set_meta("host_name", a.name)
        print("OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
