<?php
/**
 * Comptes : identifiant + mot de passe (Argon2id, ou bcrypt si Argon2 est indisponible).
 * Les mots de passe ne sont jamais stockés ni journalisés en clair.
 */
declare(strict_types=1);

final class AccountError extends Exception
{
    public int $status;
    public string $error;

    public function __construct(int $status, string $error, string $message = '')
    {
        parent::__construct($message);
        $this->status = $status;
        $this->error = $error;
    }
}

final class Accounts
{
    public const ROLES = ['admin', 'ingenieur', 'technicien', 'verificateur', 'approbateur', 'lecteur'];
    public const ROLE_LABELS = [
        'admin' => 'Administrateur', 'ingenieur' => 'Ingénieur', 'technicien' => 'Technicien',
        'verificateur' => 'Vérificateur', 'approbateur' => 'Approbateur', 'lecteur' => 'Lecteur',
    ];
    private const MIN_PASSWORD = 12;
    private const USER_MAX_FAILS = 5;
    private const IP_MAX_FAILS = 20;
    private const IP_WINDOW_MS = 900000;
    private const COMMON = ['password1234', 'motdepasse12', 'azertyuiop12', '123456789012', 'qwertyuiop12', 'administrateur'];

    private Store $s;

    public function __construct(Store $s)
    {
        $this->s = $s;
    }

    public static function algo()
    {
        return defined('PASSWORD_ARGON2ID') ? PASSWORD_ARGON2ID : PASSWORD_BCRYPT;
    }

    public static function normalize(string $u): string
    {
        return mb_strtolower(trim($u));
    }

    public static function syncRole(string $role): string
    {
        return $role === 'lecteur' ? 'read' : 'full';
    }

    public static function checkPassword(string $pw, string $username = ''): ?string
    {
        if (mb_strlen($pw) < self::MIN_PASSWORD) {
            return 'Le mot de passe doit comporter au moins ' . self::MIN_PASSWORD . ' caractères.';
        }
        if (strlen($pw) > 256) {
            return 'Mot de passe trop long.';
        }
        $base = explode('@', $username)[0];
        if ($base !== '' && str_contains(mb_strtolower($pw), $base)) {
            return "Le mot de passe ne doit pas contenir l'identifiant.";
        }
        if (in_array(mb_strtolower($pw), self::COMMON, true) || count(array_unique(mb_str_split($pw))) < 5) {
            return 'Mot de passe trop simple.';
        }
        return null;
    }

    public function count(): int
    {
        return (int)$this->s->one('SELECT COUNT(*) AS n FROM dv_users')['n'];
    }

    public function byUsername(string $u): ?array
    {
        return $this->s->one('SELECT * FROM dv_users WHERE username=?', [self::normalize($u)]);
    }

    public function byId(string $id): ?array
    {
        return $this->s->one('SELECT * FROM dv_users WHERE id=?', [$id]);
    }

    public static function pub(array $u): array
    {
        return [
            'id' => $u['id'], 'username' => $u['username'], 'display_name' => $u['display_name'], 'role' => $u['role'],
            'role_label' => self::ROLE_LABELS[$u['role']] ?? $u['role'], 'disabled' => (bool)$u['disabled'],
            'created' => (int)$u['created'], 'last_login' => (int)$u['last_login'],
        ];
    }

    public function listUsers(): array
    {
        return array_map([self::class, 'pub'], $this->s->all('SELECT * FROM dv_users ORDER BY display_name'));
    }

    public function create(string $username, string $display, string $role, string $password, string $by = ''): array
    {
        $username = self::normalize($username);
        if (!preg_match('/^[a-z0-9][a-z0-9._@-]{2,63}$/', $username)) {
            throw new AccountError(422, 'bad_username', 'Identifiant : 3 à 64 caractères (lettres minuscules, chiffres, . _ - @).');
        }
        if (!in_array($role, self::ROLES, true)) {
            throw new AccountError(422, 'bad_role', 'Rôle inconnu.');
        }
        if ($e = self::checkPassword($password, $username)) {
            throw new AccountError(422, 'weak_password', $e);
        }
        if ($this->byUsername($username) !== null) {
            throw new AccountError(409, 'username_taken', 'Cet identifiant existe déjà.');
        }
        $id = 'usr-' . Store::uuid();
        $t = Store::nowMs();
        $name = mb_substr(trim($display) !== '' ? trim($display) : $username, 0, 80);
        $this->s->exec('INSERT INTO dv_users(id,username,display_name,role,pw_hash,created,updated,disabled,failed,locked_until,last_login) VALUES(?,?,?,?,?,?,?,0,0,0,0)',
            [$id, $username, $name, $role, password_hash($password, self::algo()), $t, $t]);
        $this->s->audit($by !== '' ? $by : $id, 'user_create', "$username ($role)");
        return self::pub($this->byId($id));
    }

    private function activeAdmins(): int
    {
        return (int)$this->s->one("SELECT COUNT(*) AS n FROM dv_users WHERE role='admin' AND disabled=0")['n'];
    }

    public function update(string $id, ?string $role, ?string $display, ?bool $disabled, string $by): array
    {
        $u = $this->byId($id);
        if ($u === null) {
            throw new AccountError(404, 'not_found', 'Compte inconnu.');
        }
        if ($role !== null && !in_array($role, self::ROLES, true)) {
            throw new AccountError(422, 'bad_role', 'Rôle inconnu.');
        }
        $newRole = $role ?? $u['role'];
        $newDisabled = $disabled === null ? (int)$u['disabled'] : (int)$disabled;
        if ($u['role'] === 'admin' && ($newRole !== 'admin' || $newDisabled) && $this->activeAdmins() <= 1) {
            throw new AccountError(409, 'last_admin', "Impossible : c'est le dernier administrateur actif.");
        }
        $name = mb_substr(trim($display ?? '') !== '' ? trim($display) : $u['display_name'], 0, 80);
        $this->s->exec('UPDATE dv_users SET role=?, display_name=?, disabled=?, updated=? WHERE id=?', [$newRole, $name, $newDisabled, Store::nowMs(), $id]);
        if ($newDisabled) {
            $this->revokeDevices($id, null);
        } else {
            $this->s->exec('UPDATE dv_devices SET role=? WHERE user_id=? AND revoked=0', [self::syncRole($newRole), $id]);
        }
        $this->s->audit($by, 'user_update', "{$u['username']} role=$newRole disabled=$newDisabled");
        return self::pub($this->byId($id));
    }

    public function setPassword(string $id, string $password, string $by, ?string $keepDevice = null): void
    {
        $u = $this->byId($id);
        if ($u === null) {
            throw new AccountError(404, 'not_found', 'Compte inconnu.');
        }
        if ($e = self::checkPassword($password, $u['username'])) {
            throw new AccountError(422, 'weak_password', $e);
        }
        $this->s->exec('UPDATE dv_users SET pw_hash=?, failed=0, locked_until=0, updated=? WHERE id=?', [password_hash($password, self::algo()), Store::nowMs(), $id]);
        $this->revokeDevices($id, $keepDevice);
        $this->s->audit($by, 'user_password', $u['username']);
    }

    public function revokeDevices(string $userId, ?string $except): void
    {
        $this->s->exec('UPDATE dv_devices SET revoked=1, dkey=NULL WHERE user_id=? AND device_id <> ?', [$userId, $except ?? '']);
    }

    public function devices(): array
    {
        $rows = $this->s->all('SELECT d.device_id, d.name, d.role, d.paired_at, d.last_seen, d.revoked, u.username, u.display_name FROM dv_devices d LEFT JOIN dv_users u ON u.id = d.user_id ORDER BY d.last_seen DESC');
        return array_map(function ($r) {
            foreach (['paired_at', 'last_seen', 'revoked'] as $k) {
                $r[$k] = (int)$r[$k];
            }
            return $r;
        }, $rows);
    }

    public function ipBlocked(string $ip): bool
    {
        $this->s->exec('DELETE FROM dv_ip_failures WHERE ts < ?', [Store::nowMs() - self::IP_WINDOW_MS]);
        return (int)$this->s->one('SELECT COUNT(*) AS n FROM dv_ip_failures WHERE ip=?', [$ip])['n'] >= self::IP_MAX_FAILS;
    }

    public function ipFail(string $ip): void
    {
        $this->s->exec('INSERT INTO dv_ip_failures VALUES(?,?)', [$ip, Store::nowMs()]);
    }

    /** Vérifie identifiant + mot de passe ; même réponse que le compte existe ou non. */
    public function verify(string $username, string $password, string $ip): array
    {
        if ($this->ipBlocked($ip)) {
            throw new AccountError(429, 'too_many_attempts', 'Trop de tentatives depuis cette adresse. Réessayez plus tard.');
        }
        $u = $this->byUsername($username);
        if ($u === null) {
            password_verify($password, password_hash('leurre-' . bin2hex(random_bytes(8)), self::algo()));
            $this->ipFail($ip);
            $this->s->audit('', 'login_failed', mb_substr(self::normalize($username), 0, 64) . " ip=$ip");
            throw new AccountError(401, 'bad_credentials', 'Identifiant ou mot de passe incorrect.');
        }
        if ((int)$u['locked_until'] > Store::nowMs()) {
            $wait = intdiv((int)$u['locked_until'] - Store::nowMs(), 1000) + 1;
            throw new AccountError(429, 'account_locked', "Compte temporairement bloqué ($wait s) après plusieurs erreurs.");
        }
        if (!password_verify($password, $u['pw_hash'])) {
            $failed = (int)$u['failed'] + 1;
            $locked = $failed >= self::USER_MAX_FAILS ? Store::nowMs() + 60000 * (2 ** min($failed - self::USER_MAX_FAILS, 6)) : 0;
            $this->s->exec('UPDATE dv_users SET failed=?, locked_until=? WHERE id=?', [$failed, $locked, $u['id']]);
            $this->ipFail($ip);
            $this->s->audit($u['id'], 'login_failed', "{$u['username']} essai $failed ip=$ip");
            throw new AccountError(401, 'bad_credentials', 'Identifiant ou mot de passe incorrect.');
        }
        if ((int)$u['disabled']) {
            throw new AccountError(403, 'account_disabled', "Ce compte est désactivé. Contactez l'administrateur.");
        }
        if (password_needs_rehash($u['pw_hash'], self::algo())) {
            $this->s->exec('UPDATE dv_users SET pw_hash=? WHERE id=?', [password_hash($password, self::algo()), $u['id']]);
        }
        $this->s->exec('UPDATE dv_users SET failed=0, locked_until=0, last_login=? WHERE id=?', [Store::nowMs(), $u['id']]);
        return self::pub($this->byId($u['id']));
    }
}
