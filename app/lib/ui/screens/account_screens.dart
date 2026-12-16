import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../domain/options.dart';
import '../../services/security/security_service.dart';
import '../../services/sync/sync_client.dart';
import '../nav.dart';
import '../widgets/common.dart';

/// Adresse du module dans le navigateur : celle de la page, sans « index.html » ni fragment
/// (ex. https://whitetek.fr/divisit). Les appels vont vers <adresse>/api/v1/…
String webOrigin() {
  var path = Uri.base.path;
  if (path.endsWith('index.html')) path = path.substring(0, path.length - 'index.html'.length);
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return '${Uri.base.origin}$path';
}

const accountRoles = ['admin', 'ingenieur', 'technicien', 'verificateur', 'approbateur', 'lecteur'];

class AccountBrand extends StatelessWidget {
  const AccountBrand({super.key});
  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(color: WtColors.navy, borderRadius: BorderRadius.circular(18)),
          child: const Icon(Icons.fact_check_outlined, color: Colors.white, size: 40),
        ),
        const SizedBox(height: 12),
        Text('WHITE-TEK DiVisit', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        Text(tr('Visites techniques & rapports', 'Technical site inspection & reporting'), style: Theme.of(context).textTheme.bodyMedium),
      ]);
}

/// Navigateur : connexion par compte, installation du premier administrateur, puis l'application.
class WebAuthGate extends StatefulWidget {
  final Widget home;
  const WebAuthGate({super.key, required this.home});
  @override
  State<WebAuthGate> createState() => _WebAuthGateState();
}

class _WebAuthGateState extends State<WebAuthGate> {
  bool? _setupRequired;
  String? _known; // identifiant déjà utilisé sur cet appareil
  String? _err;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _check();
  }

  Future<void> _check() async {
    final s = AppServices.of(context);
    _known = await s.account.username;
    bool setup = false;
    try {
      final r = await http.get(Uri.parse('${webOrigin()}/api/v1/hello')).timeout(const Duration(seconds: 8));
      setup = (jsonDecode(r.body) as Map)['setup_required'] == true;
    } catch (_) {
      _err = _known == null ? tr('Serveur injoignable. Vérifiez la connexion Internet.', 'Server unreachable. Check your connection.') : null;
    }
    if (mounted) setState(() => _setupRequired = setup);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    if (_setupRequired == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_setupRequired == true && _known == null) return SetupAdminScreen(onDone: _check);
    return ValueListenableBuilder<bool>(
      valueListenable: s.security.locked,
      builder: (context, locked, _) => locked ? AccountLoginScreen(knownUser: _known, initialError: _err, onDone: () => s.account.startAutoSync()) : widget.home,
    );
  }
}

/// Écran de connexion (identifiant + mot de passe).
class AccountLoginScreen extends StatefulWidget {
  final String? knownUser;
  final String? initialError;
  final VoidCallback onDone;
  const AccountLoginScreen({super.key, this.knownUser, this.initialError, required this.onDone});
  @override
  State<AccountLoginScreen> createState() => _AccountLoginScreenState();
}

class _AccountLoginScreenState extends State<AccountLoginScreen> {
  final _user = TextEditingController();
  final _pw = TextEditingController();
  String? _err;
  bool _busy = false;
  bool _other = false;

  @override
  void initState() {
    super.initState();
    _err = widget.initialError;
  }

  Future<void> _go() async {
    final s = AppServices.of(context);
    final known = widget.knownUser != null && !_other;
    final login = known ? widget.knownUser! : _user.text.trim();
    if (login.isEmpty || _pw.text.isEmpty) return setState(() => _err = tr('Identifiant et mot de passe requis.', 'Username and password required.'));
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      if (known) {
        final r = await s.account.unlock(_pw.text);
        if (!r.ok) throw SyncException(r.message);
        if (r.message == 'hors ligne' && mounted) toast(context, tr('Connexion hors ligne : la synchronisation reprendra dès le retour du réseau.', 'Offline sign-in: sync resumes when online.'));
      } else {
        await s.account.signIn(webOrigin(), login, _pw.text, session: true);
      }
      _pw.clear();
      widget.onDone();
    } on SyncException catch (e) {
      setState(() => _err = e.message);
    } catch (e) {
      setState(() => _err = tr('Connexion impossible : serveur injoignable.', 'Cannot sign in: server unreachable.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final known = widget.knownUser != null && !_other;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const AccountBrand(),
                const SizedBox(height: 28),
                if (known)
                  ListTile(leading: const Icon(Icons.account_circle_outlined), title: Text(widget.knownUser!), subtitle: Text(tr('Compte de cet appareil', 'Account on this device')))
                else
                  TextField(
                    controller: _user,
                    autofillHints: const [AutofillHints.username],
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: tr('Identifiant', 'Username'), prefixIcon: const Icon(Icons.person_outline)),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _pw,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _go(),
                  decoration: InputDecoration(labelText: tr('Mot de passe', 'Password'), prefixIcon: const Icon(Icons.lock_outline)),
                ),
                if (_err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err!, style: const TextStyle(color: kRed))),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: _busy ? null : _go, icon: const Icon(Icons.login), label: Text(tr('Se connecter', 'Sign in'))),
                if (widget.knownUser != null)
                  TextButton(onPressed: () => setState(() => _other = !_other), child: Text(_other ? tr('Utiliser ${widget.knownUser}', 'Use ${widget.knownUser}') : tr('Autre compte', 'Other account'))),
                const SizedBox(height: 16),
                Text(
                  tr('Connexion chiffrée. Sur un appareil partagé, déconnectez-vous et effacez les données locales après usage (Paramètres › Mon compte).',
                      'Encrypted connection. On a shared device, sign out and erase local data after use (Settings › My account).'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Installation : premier compte administrateur, protégé par le code d'installation du serveur.
class SetupAdminScreen extends StatefulWidget {
  final VoidCallback onDone;
  const SetupAdminScreen({super.key, required this.onDone});
  @override
  State<SetupAdminScreen> createState() => _SetupAdminScreenState();
}

class _SetupAdminScreenState extends State<SetupAdminScreen> {
  final _code = TextEditingController();
  final _user = TextEditingController();
  final _name = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  String? _err;
  bool _busy = false;

  Future<void> _go() async {
    final s = AppServices.of(context);
    if (_pw.text != _pw2.text) return setState(() => _err = tr('Les deux mots de passe diffèrent.', 'Passwords differ.'));
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await http.post(Uri.parse('${webOrigin()}/api/v1/account/setup'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({'setup_code': _code.text.trim(), 'username': _user.text.trim(), 'display_name': _name.text.trim(), 'password': _pw.text}));
      final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (r.statusCode != 200) throw SyncException((m['message'] as String?) ?? '${m['error']}');
      await s.account.signIn(webOrigin(), _user.text.trim(), _pw.text, session: true);
      s.account.startAutoSync();
      widget.onDone();
    } on SyncException catch (e) {
      setState(() => _err = e.message);
    } catch (e) {
      setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const AccountBrand(),
                const SizedBox(height: 20),
                Text(tr('Installation : créez le compte administrateur.', 'Setup: create the administrator account.'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(controller: _code, obscureText: true, decoration: InputDecoration(labelText: tr('Code d\'installation (fourni lors du déploiement)', 'Setup code (from deployment)'))),
                TextField(controller: _user, autocorrect: false, decoration: InputDecoration(labelText: tr('Identifiant (ex. prenom.nom)', 'Username (e.g. first.last)'))),
                TextField(controller: _name, decoration: InputDecoration(labelText: tr('Nom affiché', 'Display name'))),
                TextField(controller: _pw, obscureText: true, decoration: InputDecoration(labelText: tr('Mot de passe (12 caractères minimum)', 'Password (min. 12 characters)'))),
                TextField(controller: _pw2, obscureText: true, decoration: InputDecoration(labelText: tr('Confirmer le mot de passe', 'Confirm password'))),
                if (_err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err!, style: const TextStyle(color: kRed))),
                const SizedBox(height: 16),
                FilledButton(onPressed: _busy ? null : _go, child: Text(tr('Créer le compte administrateur', 'Create administrator account'))),
              ]),
            ),
          ),
        ),
      );
}

/// Carte « Compte en ligne » (écran Synchronisation, PC / iPad / navigateur).
class AccountCard extends StatefulWidget {
  const AccountCard({super.key});
  @override
  State<AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<AccountCard> {
  String? _url;
  String? _user;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final s = AppServices.of(context);
    final u = await s.account.url;
    final n = await s.account.username;
    if (mounted) {
      setState(() {
        _url = u;
        _user = n;
      });
    }
  }

  Future<void> _connect() async {
    final s = AppServices.of(context);
    final url = TextEditingController(text: _url ?? 'https://whitetek.fr/divisit');
    final user = TextEditingController(text: _user ?? '');
    final pw = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Se connecter à un compte en ligne', 'Sign in to an online account')),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: url, decoration: InputDecoration(labelText: tr('Adresse du serveur', 'Server address'))),
            TextField(controller: user, autocorrect: false, decoration: InputDecoration(labelText: tr('Identifiant', 'Username'))),
            TextField(controller: pw, obscureText: true, decoration: InputDecoration(labelText: tr('Mot de passe', 'Password'))),
            const SizedBox(height: 8),
            Text(tr('HTTPS obligatoire. Le mot de passe n\'est pas conservé sur cet appareil.', 'HTTPS required. The password is not stored on this device.'), style: Theme.of(c).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Se connecter', 'Sign in'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      s.client.allowRemote = true;
      await s.repo.setSetting('sync.remoteEnabled', 'true');
      await runBusy(context, tr('Connexion…', 'Signing in…'), () => s.account.signIn(url.text, user.text, pw.text, session: kIsWeb));
      if (!mounted) return;
      toast(context, tr('Compte connecté. Synchronisation en cours…', 'Account connected. Syncing…'));
      s.account.startAutoSync(every: const Duration(minutes: 2));
      await _load();
    } on SyncException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final connected = _user != null;
    return SectionCard(
      title: tr('Compte en ligne', 'Online account'),
      icon: Icons.cloud_outlined,
      actions: [
        if (connected) IconButton(tooltip: tr('Synchroniser maintenant', 'Sync now'), icon: const Icon(Icons.sync), onPressed: () async {
          final r = await runBusy(context, tr('Synchronisation…', 'Syncing…'), s.account.syncNow);
          if (context.mounted) toast(context, r?.toString() ?? s.account.status.value, error: r == null);
        }),
        if (!kIsWeb) FilledButton.tonalIcon(onPressed: _connect, icon: const Icon(Icons.login), label: Text(connected ? tr('Changer', 'Change') : tr('Se connecter', 'Sign in'))),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(connected
            ? '${tr('Connecté', 'Connected')} : $_user — $_url'
            : tr('Connectez cet appareil à votre serveur DiVisit (ex. https://whitetek.fr/divisit) avec votre identifiant et votre mot de passe : les fiches créées sur la tablette, le téléphone ou le web arrivent ici.',
                'Connect this device to your DiVisit server with your username and password.')),
        ValueListenableBuilder<String>(
          valueListenable: s.account.status,
          builder: (c, v, _) => v.isEmpty ? const SizedBox.shrink() : Text(v.startsWith('ok') ? '${tr('Dernière synchronisation', 'Last sync')} : ${v.substring(3, 19).replaceAll('T', ' ')}' : v, style: Theme.of(c).textTheme.bodySmall),
        ),
        if (connected)
          Wrap(spacing: 8, children: [
            TextButton.icon(onPressed: () => push(context, const AccountSettingsScreen()), icon: const Icon(Icons.manage_accounts_outlined), label: Text(tr('Mon compte', 'My account'))),
            if (s.security.can(Perm.admin) || s.account.user.value?['role'] == 'admin')
              TextButton.icon(onPressed: () => push(context, const AccountsAdminScreen()), icon: const Icon(Icons.admin_panel_settings_outlined), label: Text(tr('Gérer les comptes', 'Manage accounts'))),
          ]),
      ]),
    );
  }
}

/// Mon compte : mot de passe, déconnexion, effacement des données locales (navigateur).
class AccountSettingsScreen extends StatelessWidget {
  const AccountSettingsScreen({super.key});

  Future<void> _changePw(BuildContext context) async {
    final s = AppServices.of(context);
    final old = await promptText(context, tr('Mot de passe actuel', 'Current password'), obscure: true);
    if (old == null || !context.mounted) return;
    final n1 = await promptText(context, tr('Nouveau mot de passe (12 caractères min.)', 'New password (min. 12 chars)'), obscure: true);
    if (n1 == null || !context.mounted) return;
    final n2 = await promptText(context, tr('Confirmer le nouveau mot de passe', 'Confirm new password'), obscure: true);
    if (n2 == null || !context.mounted) return;
    if (n1 != n2) return toast(context, tr('Les deux mots de passe diffèrent.', 'Passwords differ.'), error: true);
    try {
      await runBusy(context, tr('Modification…', 'Updating…'), () => s.account.changePassword(old, n1));
      if (context.mounted) toast(context, tr('Mot de passe modifié. Les autres appareils devront se reconnecter.', 'Password changed. Other devices must sign in again.'));
    } on SyncException catch (e) {
      if (context.mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mon compte', 'My account'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        FutureBuilder<(String?, String?)>(
          future: () async {
            return (await s.account.username, await s.account.url);
          }(),
          builder: (c, snap) => ListTile(leading: const Icon(Icons.account_circle_outlined), title: Text(snap.data?.$1 ?? ''), subtitle: Text(snap.data?.$2 ?? '')),
        ),
        ListTile(leading: const Icon(Icons.password), title: Text(tr('Changer mon mot de passe', 'Change my password')), onTap: () => _changePw(context)),
        if (kIsWeb) ...[
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(tr('Se déconnecter', 'Sign out')),
            onTap: () async {
              await s.account.syncNow();
              await s.account.signOut();
              if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever_outlined, color: kRed),
            title: Text(tr('Se déconnecter et effacer les données de ce navigateur', 'Sign out and erase this browser\'s data')),
            subtitle: Text(tr('À utiliser sur un appareil partagé. Les données restent sur le serveur.', 'Use on a shared device. Data stays on the server.')),
            onTap: () async {
              if (!await confirm(context, tr('Effacer les données locales ?', 'Erase local data?'),
                  tr('Les modifications non synchronisées seront perdues. Une synchronisation est tentée d\'abord.', 'Unsynced changes will be lost. A sync is attempted first.'), danger: true)) {
                return;
              }
              await s.account.syncNow();
              await s.account.signOut(forget: true);
              for (final t in ['entities', 'entity_versions', 'conflicts', 'audit_log', 'users', 'blobs', 'paired_devices', 'sync_peers', 'settings', 'blob_store', 'secret_store']) {
                try {
                  await s.repo.db.customStatement('DELETE FROM $t');
                } catch (_) {}
              }
              if (context.mounted) toast(context, tr('Données effacées. Fermez cet onglet.', 'Data erased. Close this tab.'));
            },
          ),
        ],
      ]),
    );
  }
}

/// Administration des comptes et des appareils (administrateurs).
class AccountsAdminScreen extends StatefulWidget {
  const AccountsAdminScreen({super.key});
  @override
  State<AccountsAdminScreen> createState() => _AccountsAdminScreenState();
}

class _AccountsAdminScreenState extends State<AccountsAdminScreen> {
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _devices = [];
  String? _err;
  bool _loading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final a = AppServices.of(context).account;
    try {
      final u = await a.users();
      final d = await a.devices();
      if (mounted) {
        setState(() {
          _users = u;
          _devices = d;
          _err = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _do(Future<void> Function() f, String ok) async {
    try {
      await f();
      if (mounted) toast(context, ok);
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    await _load();
  }

  Future<void> _create() async {
    final a = AppServices.of(context).account;
    final user = TextEditingController();
    final name = TextEditingController();
    final pw = TextEditingController();
    var role = 'technicien';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(tr('Nouveau compte', 'New account')),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: user, autocorrect: false, decoration: InputDecoration(labelText: tr('Identifiant (ex. prenom.nom)', 'Username'))),
              TextField(controller: name, decoration: InputDecoration(labelText: tr('Nom affiché', 'Display name'))),
              TextField(controller: pw, obscureText: true, decoration: InputDecoration(labelText: tr('Mot de passe provisoire (12 caractères min.)', 'Temporary password (min. 12)'))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: role,
                decoration: InputDecoration(labelText: tr('Rôle', 'Role')),
                items: [for (final r in accountRoles) DropdownMenuItem(value: r, child: Text(optLabel(roles, r)))],
                onChanged: (v) => set(() => role = v!),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Créer', 'Create'))),
          ],
        ),
      ),
    );
    if (ok == true) await _do(() => a.createUser(user.text, name.text, role, pw.text), tr('Compte créé. Communiquez le mot de passe provisoire de vive voix.', 'Account created.'));
  }

  @override
  Widget build(BuildContext context) {
    final a = AppServices.of(context).account;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Comptes et appareils', 'Accounts & devices')), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))]),
      floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.person_add_alt), label: Text(tr('Nouveau compte', 'New account'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
              if (_err != null) Text(_err!, style: const TextStyle(color: kRed)),
              SectionCard(
                title: tr('Comptes', 'Accounts'),
                icon: Icons.people_outline,
                child: Column(children: [
                  for (final u in _users)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(u['disabled'] == true ? Icons.person_off_outlined : Icons.person_outline, color: u['disabled'] == true ? kRed : null),
                      title: Text('${u['display_name']} (${u['username']})'),
                      subtitle: Text('${u['role_label']}${u['disabled'] == true ? ' · ${tr('désactivé', 'disabled')}' : ''}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v.startsWith('role:')) {
                            await _do(() => a.updateUser(u['id'] as String, role: v.substring(5)), tr('Rôle modifié.', 'Role changed.'));
                          } else if (v == 'toggle') {
                            await _do(() => a.updateUser(u['id'] as String, disabled: u['disabled'] != true), tr('Compte mis à jour.', 'Account updated.'));
                          } else if (v == 'reset') {
                            final pw = await promptText(context, tr('Nouveau mot de passe (12 caractères min.)', 'New password (min. 12)'), obscure: true);
                            if (pw != null) await _do(() => a.resetPassword(u['id'] as String, pw), tr('Mot de passe réinitialisé ; ses appareils devront se reconnecter.', 'Password reset.'));
                          }
                        },
                        itemBuilder: (c) => [
                          for (final r in accountRoles) PopupMenuItem(value: 'role:$r', child: Text('${tr('Rôle', 'Role')} : ${optLabel(roles, r)}')),
                          PopupMenuItem(value: 'reset', child: Text(tr('Réinitialiser le mot de passe', 'Reset password'))),
                          PopupMenuItem(value: 'toggle', child: Text(u['disabled'] == true ? tr('Réactiver', 'Enable') : tr('Désactiver', 'Disable'))),
                        ],
                      ),
                    ),
                ]),
              ),
              SectionCard(
                title: tr('Appareils connectés', 'Connected devices'),
                icon: Icons.devices_outlined,
                child: Column(children: [
                  for (final d in _devices)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(d['revoked'] == 1 ? Icons.block : Icons.devices_other, color: d['revoked'] == 1 ? kRed : null),
                      title: Text('${d['name']}'),
                      subtitle: Text('${d['display_name'] ?? tr('appairage par code', 'code pairing')} · ${tr('dernier accès', 'last seen')} : ${(d['last_seen'] as int? ?? 0) == 0 ? '—' : fmtDateTime(d['last_seen'] as int)}'),
                      trailing: d['revoked'] == 1
                          ? Text(tr('révoqué', 'revoked'))
                          : TextButton(onPressed: () => _do(() => a.revokeDevice(d['device_id'] as String), tr('Appareil révoqué.', 'Device revoked.')), child: Text(tr('Révoquer', 'Revoke'))),
                    ),
                ]),
              ),
            ]),
    );
  }
}
