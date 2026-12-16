<?php
/**
 * Primitives du protocole DiVisit v1 — identiques octet pour octet à l'application (Dart)
 * et au serveur Python : X25519, HKDF-SHA256, HMAC-SHA256, AES-256-GCM.
 */
declare(strict_types=1);

final class Crypto
{
    public const MAX_SKEW_MS = 300000;

    public static function newKeyPair(): array
    {
        $priv = random_bytes(32);
        return [$priv, sodium_crypto_scalarmult_base($priv)];
    }

    public static function transcript(string $clientPub, string $hostPub, string $deviceId, string $hostId): string
    {
        return hash('sha256', $clientPub . $hostPub . $deviceId . "\x00" . $hostId, true);
    }

    /** @return array{0:string,1:string} [kc, ks] */
    public static function deriveKeys(string $priv, string $theirPub, string $code, string $tr): array
    {
        if (strlen($theirPub) !== 32) {
            throw new InvalidArgumentException('bad_key');
        }
        $shared = sodium_crypto_scalarmult($priv, $theirPub);
        $okm = hash_hkdf('sha256', $shared, 64, 'divisit-pair-v1' . $tr, 'divisit-code:' . $code);
        return [substr($okm, 0, 32), substr($okm, 32, 32)];
    }

    public static function aad(string $purpose, string $path, string $deviceId, int $ts): string
    {
        return "$purpose $path $deviceId $ts";
    }

    public static function seal(string $key, string $plain, string $aad): string
    {
        $nonce = random_bytes(12);
        $tag = '';
        $ct = openssl_encrypt($plain, 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $nonce, $tag, $aad, 16);
        if ($ct === false) {
            throw new RuntimeException('seal');
        }
        return $nonce . $ct . $tag;
    }

    public static function open(string $key, string $sealed, string $aad): string
    {
        if (strlen($sealed) < 28) {
            throw new RuntimeException('message trop court');
        }
        $nonce = substr($sealed, 0, 12);
        $tag = substr($sealed, -16);
        $ct = substr($sealed, 12, -16);
        $plain = openssl_decrypt($ct, 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $nonce, $tag, $aad);
        if ($plain === false) {
            throw new RuntimeException('bad_signature');
        }
        return $plain;
    }
}
