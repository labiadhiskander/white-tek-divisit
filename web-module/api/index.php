<?php
/**
 * WHITE-TEK DiVisit — API du module web (PHP 8.1+, hébergement mutualisé OVH).
 * Même protocole que le serveur embarqué de l'application et le serveur Python :
 * chaque requête synchronisée est chiffrée AES-256-GCM avec la clé de l'appareil,
 * horodatée et protégée contre le rejeu.
 */
declare(strict_types=1);

// Prérequis de l'hébergement : message clair plutôt qu'une erreur 500 anonyme.
$dvMissing = [];
if (PHP_VERSION_ID < 80100) $dvMissing[] = 'PHP 8.1+ (version actuelle : ' . PHP_VERSION . ')';
foreach (['sodium', 'openssl', 'pdo', 'json'] as $dvExt) {
    if (!extension_loaded($dvExt)) $dvMissing[] = 'extension ' . $dvExt;
}
if ($dvMissing) {
    http_response_code(500);
    header('Content-Type: application/json');
    echo json_encode(['error' => 'server_requirements', 'message' => 'Hébergement incompatible : ' . implode(', ', $dvMissing)]);
    exit;
}

require __DIR__ . '/lib/Crypto.php';
require __DIR__ . '/lib/Store.php';
require __DIR__ . '/lib/Accounts.php';

const DV_VERSION = '1.1.0';
const DV_PROTOCOL = 1;
const CAMERA_TYPES = ['photo', 'observation', 'capture_target'];

final class Fail extends Exception
{
    public int $status;
    public string $error;

    public function __construct(int $status, string $error)
    {
        parent::__construct($error);
        $this->status = $status;
        $this->error = $error;
    }
}

header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: DENY');
header('Referrer-Policy: no-referrer');
header('Cache-Control: no-store');
header('Cross-Origin-Resource-Policy: same-origin');

function out_json($data, int $status = 200): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_PRESERVE_ZERO_FRACTION);
}

$configFile = __DIR__ . '/config.php';
if (!is_file($configFile)) {
    out_json(['error' => 'not_configured', 'message' => 'Module non configuré : copiez api/config.sample.php en api/config.php.'], 503);
    exit;
}
$config = require $configFile;
$config['data_dir'] = $config['data_dir'] ?? dirname(__DIR__) . '/data';

$fullPath = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';
$pos = strpos($fullPath, '/api/v1/');
$route = $pos === false ? '' : substr($fullPath, $pos + 8);
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

function client_ip(array $config): string
{
    if (!empty($config['trust_proxy']) && !empty($_SERVER['HTTP_X_FORWARDED_FOR'])) {
        return trim(explode(',', $_SERVER['HTTP_X_FORWARDED_FOR'])[0]);
    }
    return $_SERVER['REMOTE_ADDR'] ?? '?';
}

try {
    // HTTPS obligatoire hors poste local (les mots de passe ne circulent jamais en clair).
    $https = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') || (($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https')
        || (($_SERVER['SERVER_PORT'] ?? '') === '443');
    $local = in_array($_SERVER['REMOTE_ADDR'] ?? '', ['127.0.0.1', '::1'], true);
    if (!$https && !$local && empty($config['allow_http'])) {
        throw new Fail(403, 'https_required');
    }

    $store = new Store($config);
    $acc = new Accounts($store);
    $raw = file_get_contents('php://input') ?: '';
    $json = function () use ($raw) {
        $j = json_decode($raw, true);
        if (!is_array($j)) {
            throw new Fail(400, 'bad_request');
        }
        return $j;
    };

    // ------------------------------------------------ appareil authentifié (protocole v1)
    $auth = function () use ($store, $acc, $raw, $fullPath): array {
        $deviceId = $_SERVER['HTTP_X_DV_DEVICE'] ?? '';
        $tsRaw = $_SERVER['HTTP_X_DV_TIME'] ?? '';
        if ($deviceId === '' || !ctype_digit($tsRaw)) {
            throw new Fail(401, 'unauthenticated');
        }
        $ts = (int)$tsRaw;
        if (abs(Store::nowMs() - $ts) > Crypto::MAX_SKEW_MS) {
            throw new Fail(401, 'clock_skew');
        }
        $dev = $store->device($deviceId);
        if ($dev === null || (int)$dev['revoked'] || $dev['dkey'] === null || $dev['dkey'] === '') {
            throw new Fail(401, 'unknown_device');
        }
        if (!empty($dev['user_id'])) {
            $owner = $acc->byId($dev['user_id']);
            if ($owner === null || (int)$owner['disabled']) {
                throw new Fail(401, 'unknown_device');
            }
        }
        if ($store->nonceSeen($deviceId . ':' . base64_encode(substr($raw, 0, 12)), 2 * Crypto::MAX_SKEW_MS)) {
            throw new Fail(401, 'replay');
        }
        try {
            $plain = Crypto::open($dev['dkey'], $raw, Crypto::aad('req', $fullPath, $deviceId, $ts));
        } catch (Throwable $e) {
            throw new Fail(401, 'bad_signature');
        }
        $store->touchDevice($deviceId);
        return [$dev, $ts, $plain];
    };
    $sealed = function (array $dev, int $ts, string $plain, array $headers = []) use ($fullPath): void {
        http_response_code(200);
        header('Content-Type: application/octet-stream');
        foreach ($headers as $k => $v) {
            header("$k: $v");
        }
        echo Crypto::seal($dev['dkey'], $plain, Crypto::aad('resp', $fullPath, $dev['device_id'], $ts));
    };
    $secure = function (callable $handler) use ($auth, $sealed): void {
        [$dev, $ts, $plain] = $auth();
        $body = $plain === '' ? [] : json_decode($plain, false);
        $res = $handler($dev, $body ?? new stdClass());
        $sealed($dev, $ts, json_encode($res, JSON_UNESCAPED_UNICODE | JSON_PRESERVE_ZERO_FRACTION));
    };
    $owner = function (array $dev) use ($acc): array {
        if (empty($dev['user_id'])) {
            throw new Fail(403, 'no_account');
        }
        $u = $acc->byId($dev['user_id']);
        if ($u === null) {
            throw new Fail(401, 'unknown_device');
        }
        return $u;
    };
    $ip = client_ip($config);

    switch (true) {
        case $route === 'hello' && $method === 'GET':
            out_json(['app' => 'divisit', 'protocol' => DV_PROTOCOL, 'host_id' => $store->meta('host_id'), 'host_name' => $store->meta('host_name'),
                'pairing_open' => false, 'server' => DV_VERSION . '-php', 'accounts' => true, 'setup_required' => $acc->count() === 0]);
            break;

        case $route === 'account/setup' && $method === 'POST':
            $expected = (string)($config['setup_code'] ?? '');
            if ($acc->count() > 0) {
                throw new Fail(409, 'already_setup');
            }
            if ($acc->ipBlocked($ip)) {
                throw new Fail(429, 'too_many_attempts');
            }
            $b = $json();
            if (strlen($expected) < 12 || str_starts_with($expected, 'CHANGEZ') || !hash_equals($expected, (string)($b['setup_code'] ?? ''))) {
                $acc->ipFail($ip);
                $store->audit('', 'setup_failed', $ip);
                throw new AccountError(403, 'bad_setup_code', "Code d'installation incorrect (paramètre setup_code de api/config.php, 12 caractères minimum).");
            }
            $u = $acc->create((string)($b['username'] ?? ''), (string)($b['display_name'] ?? ''), 'admin', (string)($b['password'] ?? ''));
            out_json(['ok' => true, 'user' => $u]);
            break;

        case $route === 'login/start' && $method === 'POST':
            $b = $json();
            $deviceId = mb_substr((string)$b['device_id'], 0, 100);
            $clientPub = base64_decode((string)$b['client_pub'], true);
            if ($clientPub === false || strlen($clientPub) !== 32) {
                throw new Fail(400, 'bad_key');
            }
            [$priv, $hostPub] = Crypto::newKeyPair();
            $hostId = $store->meta('host_id');
            $tr = Crypto::transcript($clientPub, $hostPub, $deviceId, $hostId);
            [$kc, $ks] = Crypto::deriveKeys($priv, $clientPub, 'login', $tr);
            $store->exec('DELETE FROM dv_pending_logins WHERE created < ?', [Store::nowMs() - 120000]);
            $store->execBin($store->replace() . ' INTO dv_pending_logins VALUES(?,?,?,?,?,?,?)',
                [$deviceId, $kc, $ks, $tr, mb_substr((string)($b['device_name'] ?? $deviceId), 0, 100), Accounts::normalize((string)($b['username'] ?? '')), Store::nowMs()]);
            out_json(['host_id' => $hostId, 'host_name' => $store->meta('host_name'), 'host_pub' => base64_encode($hostPub)]);
            break;

        case $route === 'login/finish' && $method === 'POST':
            $b = $json();
            $deviceId = mb_substr((string)$b['device_id'], 0, 100);
            $p = $store->one('SELECT * FROM dv_pending_logins WHERE device_id=?', [$deviceId]);
            $store->exec('DELETE FROM dv_pending_logins WHERE device_id=?', [$deviceId]);
            if ($p === null || (int)$p['created'] < Store::nowMs() - 120000) {
                throw new Fail(403, 'login_expired');
            }
            $kc = Store::bin($p['kc']);
            $ks = Store::bin($p['ks']);
            $tr = Store::bin($p['tr']);
            try {
                $cred = json_decode(Crypto::open($kc, base64_decode((string)$b['sealed'], true) ?: '', 'login ' . $tr), true);
            } catch (Throwable $e) {
                throw new Fail(400, 'bad_request');
            }
            $user = $acc->verify((string)$p['username'], (string)($cred['password'] ?? ''), $ip);
            $store->addDevice($deviceId, (string)$p['name'], Accounts::syncRole($user['role']), $ks, $user['id']);
            $store->audit($deviceId, 'login', "{$user['username']} — {$p['name']} ip=$ip");
            $outPlain = json_encode(['ok' => true, 'user' => $user], JSON_UNESCAPED_UNICODE);
            out_json(['sealed' => base64_encode(Crypto::seal($kc, $outPlain, 'login-ok ' . $tr))]);
            break;

        case $route === 'ping' && $method === 'POST':
            $secure(fn($dev, $b) => ['host_time' => Store::nowMs(), 'max_seq' => $store->maxSeq()]);
            break;

        case $route === 'sync/push' && $method === 'POST':
            $secure(function ($dev, $body) use ($store) {
                if ($dev['role'] === 'read') {
                    throw new Fail(403, 'read_only_device');
                }
                $results = [];
                foreach (($body->changes ?? []) as $ch) {
                    $row = $ch->row;
                    if ($dev['role'] === 'camera' && !in_array($row->type ?? '', CAMERA_TYPES, true)) {
                        $results[] = ['id' => $row->id, 'error' => 'forbidden_type'];
                        continue;
                    }
                    [$v, $conflict] = $store->acceptPush($row, (int)($ch->base_version ?? 0));
                    $results[] = $v !== null ? ['id' => $row->id, 'accepted_version' => $v] : ['id' => $row->id, 'conflict' => $conflict];
                }
                $store->audit($dev['device_id'], 'push', (string)count($results));
                return ['results' => $results, 'max_seq' => $store->maxSeq()];
            });
            break;

        case $route === 'sync/pull' && $method === 'POST':
            $secure(function ($dev, $body) use ($store) {
                $since = (int)($body->since ?? 0);
                $limit = max(1, min(500, (int)($body->limit ?? 200)));
                $rows = $store->changesSince($since, $limit + 1);
                $batch = array_slice($rows, 0, $limit);
                return ['changes' => $batch, 'next' => $batch ? end($batch)->seq : $since, 'more' => count($rows) > $limit];
            });
            break;

        case $route === 'blobs/missing' && $method === 'POST':
            $secure(fn($dev, $b) => ['missing' => array_values(array_filter((array)($b->hashes ?? []), fn($h) => !$store->hasBlob((string)$h)))]);
            break;

        case str_starts_with($route, 'blobs/put/') && $method === 'POST':
            [$dev, $ts, $plain] = $auth();
            if ($dev['role'] === 'read') {
                throw new Fail(403, 'read_only_device');
            }
            try {
                $store->putBlob(substr($route, 10), $plain, (string)($_GET['name'] ?? 'file.bin'));
            } catch (RuntimeException $e) {
                throw new Fail(422, 'integrity');
            }
            $sealed($dev, $ts, '{"ok":true}');
            break;

        case str_starts_with($route, 'blobs/get/') && $method === 'POST':
            [$dev, $ts] = $auth();
            $got = $store->getBlob(substr($route, 10));
            if ($got === null) {
                throw new Fail(404, 'not_found');
            }
            $sealed($dev, $ts, $got[0], ['x-dv-name' => rawurlencode($got[1])]);
            break;

        case $route === 'account/me' && $method === 'POST':
            $secure(function ($dev) use ($owner) {
                $roles = [];
                foreach (Accounts::ROLES as $r) {
                    $roles[] = ['code' => $r, 'label' => Accounts::ROLE_LABELS[$r]];
                }
                return ['user' => Accounts::pub($owner($dev)), 'roles' => $roles];
            });
            break;

        case $route === 'account/password' && $method === 'POST':
            $secure(function ($dev, $b) use ($owner, $acc) {
                $u = $owner($dev);
                $acc->verify($u['username'], (string)($b->old_password ?? ''), 'device:' . $dev['device_id']);
                $acc->setPassword($u['id'], (string)($b->new_password ?? ''), $u['id'], $dev['device_id']);
                return ['ok' => true];
            });
            break;

        case $route === 'account/admin' && $method === 'POST':
            $secure(function ($dev, $b) use ($owner, $acc, $store) {
                $me = $owner($dev);
                if ($me['role'] !== 'admin' || (int)$me['disabled']) {
                    throw new Fail(403, 'admin_only');
                }
                switch ($b->op ?? '') {
                    case 'list_users':
                        return ['users' => $acc->listUsers()];
                    case 'create_user':
                        return ['user' => $acc->create((string)($b->username ?? ''), (string)($b->display_name ?? ''), (string)($b->role ?? 'technicien'), (string)($b->password ?? ''), $me['id'])];
                    case 'update_user':
                        return ['user' => $acc->update((string)$b->user_id, isset($b->role) ? (string)$b->role : null,
                            isset($b->display_name) ? (string)$b->display_name : null, isset($b->disabled) ? (bool)$b->disabled : null, $me['id'])];
                    case 'reset_password':
                        $acc->setPassword((string)$b->user_id, (string)($b->password ?? ''), $me['id']);
                        return ['ok' => true];
                    case 'list_devices':
                        return ['devices' => $acc->devices()];
                    case 'revoke_device':
                        return ['ok' => $store->revoke((string)$b->device_id)];
                    case 'audit':
                        return ['audit' => $store->all('SELECT ts, device, action, details FROM dv_audit ORDER BY ts DESC LIMIT 300')];
                }
                throw new Fail(400, 'unknown_op');
            });
            break;

        default:
            throw new Fail(404, 'not_found');
    }
} catch (AccountError $e) {
    out_json(['error' => $e->error, 'message' => $e->getMessage()], $e->status);
} catch (Fail $e) {
    out_json(['error' => $e->error], $e->status);
} catch (Throwable $e) {
    error_log('DiVisit API: ' . $e->getMessage());
    out_json(['error' => 'server_error'], 500);
}
