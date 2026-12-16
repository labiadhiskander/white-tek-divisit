<?php
/**
 * Stockage du module : base SQLite (fichier dans data/) ou MySQL (base OVH), via PDO,
 * et fichiers (photos, documents) adressés par SHA-256 dans data/blobs/.
 */
declare(strict_types=1);

final class Store
{
    public PDO $db;
    public string $driver;
    private string $dataDir;
    public const CONTENT_KEYS = ['parent_id', 'project_id', 'visit_id', 'room_id', 'lot_code', 'sort_order', 'data', 'deleted'];

    public function __construct(array $config)
    {
        $this->dataDir = rtrim($config['data_dir'], '/\\');
        if (!is_dir($this->dataDir . '/blobs')) {
            mkdir($this->dataDir . '/blobs', 0750, true);
        }
        $opts = [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC];
        if (($config['db']['driver'] ?? 'sqlite') === 'mysql') {
            $c = $config['db'];
            $dsn = sprintf('mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4', $c['host'], (int)($c['port'] ?? 3306), $c['name']);
            $this->db = new PDO($dsn, $c['user'], $c['password'], $opts);
            $this->driver = 'mysql';
        } else {
            $this->db = new PDO('sqlite:' . $this->dataDir . '/divisit.sqlite', null, null, $opts);
            $this->db->exec('PRAGMA journal_mode=WAL');
            $this->db->exec('PRAGMA busy_timeout=10000');
            $this->driver = 'sqlite';
        }
        $this->migrate();
        if ($this->meta('host_id') === null) {
            $this->setMeta('host_id', 'srv-' . self::uuid());
            $this->setMeta('host_name', $config['host_name'] ?? 'DiVisit — whitetek.fr');
        }
    }

    public static function nowMs(): int
    {
        return (int)floor(microtime(true) * 1000);
    }

    public static function uuid(): string
    {
        $b = random_bytes(16);
        $b[6] = chr((ord($b[6]) & 0x0f) | 0x40);
        $b[8] = chr((ord($b[8]) & 0x3f) | 0x80);
        return vsprintf('%s%s-%s-%s-%s-%s%s%s', str_split(bin2hex($b), 4));
    }

    private function migrate(): void
    {
        $my = $this->driver === 'mysql';
        $k = $my ? 'VARCHAR(191)' : 'TEXT';
        $blob = $my ? 'LONGBLOB' : 'BLOB';
        $long = $my ? 'LONGTEXT' : 'TEXT';
        $big = $my ? 'BIGINT' : 'INTEGER';
        $engine = $my ? ' ENGINE=InnoDB DEFAULT CHARSET=utf8mb4' : '';
        $stmts = [
            "CREATE TABLE IF NOT EXISTS dv_entities (id $k PRIMARY KEY, type $k NOT NULL, row_json $long NOT NULL, version $big NOT NULL, seq $big NOT NULL, updated_at $big NOT NULL)$engine",
            "CREATE TABLE IF NOT EXISTS dv_devices (device_id $k PRIMARY KEY, name $k, role $k, dkey $blob, paired_at $big, last_seen $big DEFAULT 0, revoked INTEGER DEFAULT 0, user_id $k)$engine",
            "CREATE TABLE IF NOT EXISTS dv_blobs (sha $k PRIMARY KEY, name $k, size $big, created $big)$engine",
            "CREATE TABLE IF NOT EXISTS dv_meta (mkey $k PRIMARY KEY, mvalue $long)$engine",
            "CREATE TABLE IF NOT EXISTS dv_audit (ts $big, device $k, action $k, details $long)$engine",
            "CREATE TABLE IF NOT EXISTS dv_nonces (nonce $k PRIMARY KEY, ts $big)$engine",
            "CREATE TABLE IF NOT EXISTS dv_users (id $k PRIMARY KEY, username $k UNIQUE NOT NULL, display_name $k NOT NULL, role $k NOT NULL, pw_hash $long NOT NULL, created $big, updated $big, disabled INTEGER DEFAULT 0, failed INTEGER DEFAULT 0, locked_until $big DEFAULT 0, last_login $big DEFAULT 0)$engine",
            "CREATE TABLE IF NOT EXISTS dv_ip_failures (ip $k, ts $big)$engine",
            "CREATE TABLE IF NOT EXISTS dv_pending_logins (device_id $k PRIMARY KEY, kc $blob, ks $blob, tr $blob, name $k, username $k, created $big)$engine",
        ];
        foreach ($stmts as $s) {
            $this->db->exec($s);
        }
        try {
            $this->db->exec('CREATE INDEX ix_dv_entities_seq ON dv_entities(seq)');
        } catch (PDOException $e) { /* déjà créé */
        }
        try {
            $this->db->exec('CREATE INDEX ix_dv_ip ON dv_ip_failures(ip, ts)');
        } catch (PDOException $e) { /* déjà créé */
        }
    }

    public function replace(): string
    {
        return $this->driver === 'mysql' ? 'REPLACE' : 'INSERT OR REPLACE';
    }

    public function one(string $sql, array $p = []): ?array
    {
        $st = $this->db->prepare($sql);
        $st->execute($p);
        $r = $st->fetch();
        return $r === false ? null : $r;
    }

    public function all(string $sql, array $p = []): array
    {
        $st = $this->db->prepare($sql);
        $st->execute($p);
        return $st->fetchAll();
    }

    public function exec(string $sql, array $p = []): int
    {
        $st = $this->db->prepare($sql);
        $st->execute($p);
        return $st->rowCount();
    }

    /** Insertion de données binaires (clés). */
    public function execBin(string $sql, array $p): void
    {
        $st = $this->db->prepare($sql);
        foreach (array_values($p) as $i => $v) {
            $st->bindValue($i + 1, $v, is_int($v) ? PDO::PARAM_INT : (is_string($v) && !mb_check_encoding($v, 'UTF-8') ? PDO::PARAM_LOB : PDO::PARAM_STR));
        }
        $st->execute();
    }

    public static function bin($v): ?string
    {
        if ($v === null) {
            return null;
        }
        return is_resource($v) ? stream_get_contents($v) : (string)$v;
    }

    // ---------------------------------------------------------------- méta
    public function meta(string $key): ?string
    {
        $r = $this->one('SELECT mvalue FROM dv_meta WHERE mkey=?', [$key]);
        return $r['mvalue'] ?? null;
    }

    public function setMeta(string $key, string $value): void
    {
        $this->exec($this->replace() . ' INTO dv_meta(mkey, mvalue) VALUES(?,?)', [$key, $value]);
    }

    public function audit(string $device, string $action, string $details = ''): void
    {
        $this->exec('INSERT INTO dv_audit VALUES(?,?,?,?)', [self::nowMs(), $device, $action, mb_substr($details, 0, 500)]);
    }

    // ------------------------------------------------------------- entités
    public function maxSeq(): int
    {
        return (int)($this->one('SELECT COALESCE(MAX(seq),0) AS m FROM dv_entities')['m'] ?? 0);
    }

    private static function fingerprint(array $row): array
    {
        $f = [];
        foreach (self::CONTENT_KEYS as $k) {
            $f[$k] = $k === 'deleted' ? (bool)($row[$k] ?? false) : ($row[$k] ?? null);
        }
        return $f;
    }

    private static function canon($v)
    {
        if (is_array($v)) {
            if (array_is_list($v)) {
                return array_map([self::class, 'canon'], $v);
            }
            ksort($v);
            return array_map([self::class, 'canon'], $v);
        }
        if (is_float($v) && floor($v) == $v && abs($v) < 1e15) {
            return (int)$v;
        }
        return $v;
    }

    /** @return array{0:?int,1:?array} [version acceptée, ligne en conflit] */
    /**
     * Les lignes sont manipulées en objets (stdClass) pour conserver exactement le JSON
     * de l'application ({} reste un objet, 3.0 reste un nombre décimal).
     */
    public function acceptPush(object $row, int $baseVersion): array
    {
        $lock = $this->lock();
        try {
            $cur = $this->one('SELECT row_json, version FROM dv_entities WHERE id=?', [(string)$row->id]);
            $asArray = fn($o) => json_decode(json_encode($o, JSON_PRESERVE_ZERO_FRACTION), true);
            if ($cur !== null) {
                $curRow = json_decode($cur['row_json']);
                if (self::canon(self::fingerprint($asArray($curRow))) == self::canon(self::fingerprint($asArray($row)))) {
                    return [max((int)$cur['version'], (int)$row->version), null];
                }
                if ((int)$cur['version'] !== $baseVersion) {
                    return [null, $curRow];
                }
                $version = (int)$row->version > (int)$cur['version'] ? (int)$row->version : (int)$cur['version'] + 1;
            } else {
                $version = (int)$row->version;
            }
            $row->version = $version;
            $seq = $this->maxSeq() + 1;
            $this->exec($this->replace() . ' INTO dv_entities(id,type,row_json,version,seq,updated_at) VALUES(?,?,?,?,?,?)',
                [(string)$row->id, (string)$row->type, json_encode($row, JSON_UNESCAPED_UNICODE | JSON_PRESERVE_ZERO_FRACTION), $version, $seq, self::nowMs()]);
            return [$version, null];
        } finally {
            $this->unlock($lock);
        }
    }

    private function lock()
    {
        if ($this->driver === 'mysql') {
            $this->one("SELECT GET_LOCK('divisit_push', 20) AS l");
            return 'mysql';
        }
        $this->db->exec('BEGIN IMMEDIATE');
        return 'sqlite';
    }

    private function unlock($l): void
    {
        if ($l === 'mysql') {
            $this->one("SELECT RELEASE_LOCK('divisit_push') AS l");
        } else {
            $this->db->exec('COMMIT');
        }
    }

    public function changesSince(int $since, int $limit): array
    {
        $rows = $this->all('SELECT row_json, seq FROM dv_entities WHERE seq > ? ORDER BY seq LIMIT ' . (int)$limit, [$since]);
        return array_map(function ($r) {
            $o = json_decode($r['row_json']);
            $o->seq = (int)$r['seq'];
            return $o;
        }, $rows);
    }

    // ------------------------------------------------------------ fichiers
    private function blobPath(string $sha): string
    {
        return $this->dataDir . '/blobs/' . substr($sha, 0, 2) . '/' . $sha;
    }

    public static function validSha(string $sha): bool
    {
        return (bool)preg_match('/^[0-9a-f]{64}$/', $sha);
    }

    public function hasBlob(string $sha): bool
    {
        return self::validSha($sha) && is_file($this->blobPath($sha));
    }

    public function putBlob(string $sha, string $data, string $name): void
    {
        if (!self::validSha($sha) || hash('sha256', $data) !== $sha) {
            throw new RuntimeException('integrity');
        }
        $p = $this->blobPath($sha);
        if (!is_dir(dirname($p))) {
            mkdir(dirname($p), 0750, true);
        }
        if (!is_file($p)) {
            $tmp = $p . '.part' . bin2hex(random_bytes(4));
            file_put_contents($tmp, $data, LOCK_EX);
            rename($tmp, $p);
        }
        $this->exec($this->replace() . ' INTO dv_blobs VALUES(?,?,?,?)', [$sha, mb_substr(basename($name), 0, 180), strlen($data), self::nowMs()]);
    }

    /** @return ?array{0:string,1:string} */
    public function getBlob(string $sha): ?array
    {
        if (!$this->hasBlob($sha)) {
            return null;
        }
        $r = $this->one('SELECT name FROM dv_blobs WHERE sha=?', [$sha]);
        return [file_get_contents($this->blobPath($sha)), $r['name'] ?? $sha];
    }

    // ------------------------------------------------------------ appareils
    public function device(string $id): ?array
    {
        $d = $this->one('SELECT * FROM dv_devices WHERE device_id=?', [$id]);
        if ($d !== null) {
            $d['dkey'] = self::bin($d['dkey']);
        }
        return $d;
    }

    public function addDevice(string $id, string $name, string $role, string $key, ?string $userId): void
    {
        $this->execBin($this->replace() . ' INTO dv_devices(device_id,name,role,dkey,paired_at,last_seen,revoked,user_id) VALUES(?,?,?,?,?,?,?,?)',
            [$id, $name, $role, $key, self::nowMs(), 0, 0, $userId]);
    }

    public function touchDevice(string $id): void
    {
        $this->exec('UPDATE dv_devices SET last_seen=? WHERE device_id=?', [self::nowMs(), $id]);
    }

    public function revoke(string $id): bool
    {
        $n = $this->exec('UPDATE dv_devices SET revoked=1, dkey=NULL WHERE device_id=?', [$id]);
        $this->audit($id, 'revoke');
        return $n > 0;
    }

    public function nonceSeen(string $nonce, int $maxAgeMs): bool
    {
        $this->exec('DELETE FROM dv_nonces WHERE ts < ?', [self::nowMs() - $maxAgeMs]);
        try {
            $this->exec('INSERT INTO dv_nonces VALUES(?,?)', [$nonce, self::nowMs()]);
            return false;
        } catch (PDOException $e) {
            return true;
        }
    }
}
