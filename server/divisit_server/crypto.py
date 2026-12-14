"""Primitives du protocole DiVisit v1, compatibles octet pour octet avec l'application Dart."""
from __future__ import annotations

import hashlib
import hmac
import os
import secrets

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives import serialization

MAX_SKEW_MS = 5 * 60 * 1000


def random_code() -> str:
    return str(secrets.randbelow(900000) + 100000)


def new_private() -> X25519PrivateKey:
    return X25519PrivateKey.generate()


def private_bytes(k: X25519PrivateKey) -> bytes:
    return k.private_bytes(serialization.Encoding.Raw, serialization.PrivateFormat.Raw, serialization.NoEncryption())


def public_bytes(k: X25519PrivateKey) -> bytes:
    return k.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)


def transcript(client_pub: bytes, host_pub: bytes, device_id: str, host_id: str) -> bytes:
    return hashlib.sha256(client_pub + host_pub + device_id.encode() + b"\x00" + host_id.encode()).digest()


def derive_keys(priv: X25519PrivateKey, their_pub: bytes, code: str, tr: bytes) -> tuple[bytes, bytes]:
    shared = priv.exchange(X25519PublicKey.from_public_bytes(their_pub))
    okm = HKDF(algorithm=hashes.SHA256(), length=64, salt=f"divisit-code:{code}".encode(), info=b"divisit-pair-v1" + tr).derive(shared)
    return okm[:32], okm[32:]


def proof(kc: bytes, who: str, tr: bytes) -> bytes:
    return hmac.new(kc, who.encode() + tr, hashlib.sha256).digest()


def aad(purpose: str, path: str, device_id: str, ts: int) -> bytes:
    return f"{purpose} {path} {device_id} {ts}".encode()


def seal(key: bytes, plain: bytes, ad: bytes) -> bytes:
    nonce = os.urandom(12)
    return nonce + AESGCM(key).encrypt(nonce, plain, ad)


def open_sealed(key: bytes, sealed: bytes, ad: bytes) -> bytes:
    if len(sealed) < 28:
        raise ValueError("message trop court")
    return AESGCM(key).decrypt(sealed[:12], sealed[12:], ad)
