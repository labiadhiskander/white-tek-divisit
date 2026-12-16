import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import 'package:drift/drift.dart' show OrderingTerm;

import '../../data/db.dart';
import '../../domain/options.dart';
import '../../seed/demo.dart';
import '../../services/ai/ai_service.dart';
import '../../services/backup/backup.dart';
import '../../services/security/security_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import 'account_screens.dart';
import '../widgets/entity_list.dart';
import '../widgets/files.dart';

const appVersion = '1.1.0';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final admin = s.security.can(Perm.admin);
    final u = s.security.current.value;
    Widget tile(IconData i, String fr, String en, Widget page, {String? sub}) =>
        ListTile(leading: Icon(i), title: Text(tr(fr, en)), subtitle: sub == null ? null : Text(sub), trailing: const Icon(Icons.chevron_right), onTap: () => push(context, page));
    return Scaffold(
      appBar: AppBar(title: Text(tr('Paramètres', 'Settings'))),
      body: ListView(children: [
        ListTile(leading: CircleAvatar(child: Text(u?.initials ?? '?')), title: Text(u?.name ?? ''), subtitle: Text(optLabel(roles, u?.role)), trailing: TextButton(onPressed: kIsWeb ? () => s.account.signOut() : s.security.logout, child: Text(kIsWeb ? tr('Se déconnecter', 'Sign out') : tr('Changer d\'utilisateur', 'Switch user')))),
        const Divider(),
        tile(Icons.palette_outlined, 'Apparence et langue', 'Appearance & language', const _AppearancePage()),
        if (admin) tile(Icons.branding_watermark_outlined, 'Identité visuelle des rapports', 'Report branding', const _BrandingPage()),
        if (kIsWeb) tile(Icons.manage_accounts_outlined, 'Mon compte', 'My account', const AccountSettingsScreen()),
        if (kIsWeb && admin) tile(Icons.admin_panel_settings_outlined, 'Comptes et appareils', 'Accounts & devices', const AccountsAdminScreen()),
        if (!kIsWeb) tile(Icons.security, 'Sécurité et utilisateurs', 'Security & users', const _SecurityPage()),
        if (!kIsWeb && s.security.can(Perm.backup)) tile(Icons.backup_outlined, 'Sauvegarde et restauration', 'Backup & restore', const _BackupPage()),
        tile(Icons.tune, 'Synchronisation et photos', 'Sync & photos', const _SyncPrefsPage()),
        if (admin) tile(Icons.auto_awesome_outlined, 'Assistance IA (facultative)', 'AI assistance (optional)', const _AiPage()),
        tile(Icons.science_outlined, 'Données de démonstration', 'Demo data', const _DemoPage()),
        if (admin) tile(Icons.receipt_long_outlined, 'Journal des opérations', 'Audit log', const _AuditPage()),
        if (s.security.can(Perm.delete)) tile(Icons.delete_outline, 'Corbeille', 'Trash', const _TrashPage()),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text('WHITE-TEK DiVisit $appVersion'),
          subtitle: Text('${tr('Appareil', 'Device')} : ${s.deviceName} · ${s.repo.deviceId}'),
          onTap: () => showLicensePage(context: context, applicationName: 'WHITE-TEK DiVisit', applicationVersion: appVersion, applicationLegalese: '© WHITE-TEK Engineering & Consulting'),
        ),
      ]),
    );
  }
}

class _AppearancePage extends StatelessWidget {
  const _AppearancePage();
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final prefs = s.prefs;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Apparence et langue', 'Appearance & language'))),
      body: AnimatedBuilder(
        animation: Listenable.merge([prefs.themeMode, prefs.textScale, prefs.primary, prefs.accent, prefs.background, I18n.lang]),
        builder: (c, _) => ListView(padding: const EdgeInsets.all(16), children: [
          Text(tr('Thème', 'Theme')),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'system', label: Text(tr('Système', 'System'))),
              ButtonSegment(value: 'light', label: Text(tr('Clair', 'Light'))),
              ButtonSegment(value: 'dark', label: Text(tr('Sombre', 'Dark'))),
            ],
            selected: {prefs.themeMode.value},
            onSelectionChanged: (v) {
              prefs.themeMode.value = v.first;
              s.repo.setSetting('ui.theme', v.first);
            },
          ),
          const SizedBox(height: 16),
          Text(tr('Couleurs de l\'interface (cet appareil)', 'Interface colours (this device)'), style: Theme.of(c).textTheme.titleSmall),
          _ColorRow(label: tr('Couleur principale (barres, boutons)', 'Primary (bars, buttons)'), presets: uiPrimaryPresets, value: prefs.primary, keyName: 'ui.primary'),
          _ColorRow(label: tr('Couleur d\'accent', 'Accent colour'), presets: uiAccentPresets, value: prefs.accent, keyName: 'ui.accent'),
          _ColorRow(label: tr('Fond (thème clair)', 'Background (light theme)'), presets: uiBackgroundPresets, value: prefs.background, keyName: 'ui.background'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.restart_alt),
              label: Text(tr('Couleurs WHITE-TEK par défaut', 'Default WHITE-TEK colours')),
              onPressed: () {
                prefs.primary.value = 0xFF0B1F3A;
                prefs.accent.value = 0xFF1A73E8;
                prefs.background.value = 0xFFF1F3F4;
                for (final k in ['ui.primary', 'ui.accent', 'ui.background']) {
                  s.repo.db.customStatement('DELETE FROM settings WHERE key = ?', [k]);
                }
              },
            ),
          ),
          const SizedBox(height: 16),
          Text('${tr('Taille du texte', 'Text size')} : ${(prefs.textScale.value * 100).round()} %'),
          Slider(
            min: 0.85,
            max: 1.4,
            divisions: 11,
            value: prefs.textScale.value,
            onChanged: (v) => prefs.textScale.value = v,
            onChangeEnd: (v) => s.repo.setSetting('ui.textScale', '$v'),
          ),
          const SizedBox(height: 16),
          Text(tr('Langue', 'Language')),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'fr', label: Text('Français')), ButtonSegment(value: 'en', label: Text('English'))],
            selected: {I18n.lang.value},
            onSelectionChanged: (v) {
              I18n.lang.value = v.first;
              s.repo.setSetting('ui.lang', v.first);
            },
          ),
          const SizedBox(height: 8),
          Text(tr('Les rapports sont produits en français.', 'Reports are produced in French.'), style: Theme.of(c).textTheme.bodySmall),
        ]),
      ),
    );
  }
}

/// Choix d'une couleur : pastilles prédéfinies + code hexadécimal libre.
class _ColorRow extends StatelessWidget {
  final String label;
  final List<int> presets;
  final ValueNotifier<int> value;
  final String keyName;
  const _ColorRow({required this.label, required this.presets, required this.value, required this.keyName});

  void _set(BuildContext context, int c) {
    value.value = c;
    AppServices.of(context).repo.setSetting(keyName, '$c');
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$label — ${hexOf(value.value)}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final c in presets)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _set(context, c),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.black12,
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Color(c),
                    child: value.value == c ? Icon(Icons.check, size: 18, color: Color(c).computeLuminance() > 0.5 ? Colors.black : Colors.white) : null,
                  ),
                ),
              ),
            ActionChip(
              avatar: const Icon(Icons.colorize, size: 18),
              label: Text(tr('Autre…', 'Other…')),
              onPressed: () async {
                final v = await promptText(context, tr('Code couleur (ex. #0B1F3A)', 'Colour code (e.g. #0B1F3A)'), initial: hexOf(value.value));
                if (v == null || !context.mounted) return;
                final c = parseHexColor(v);
                if (c == null) return toast(context, tr('Code couleur invalide.', 'Invalid colour code.'), error: true);
                _set(context, c);
              },
            ),
          ]),
        ]),
      );
}

/// Champ texte lié à un paramètre.
class _SettingField extends StatefulWidget {
  final String keyName;
  final String label;
  final String def;
  final bool multiline;
  const _SettingField(this.keyName, this.label, {this.def = '', this.multiline = false});
  @override
  State<_SettingField> createState() => _SettingFieldState();
}

class _SettingFieldState extends State<_SettingField> {
  final _c = TextEditingController();
  final _deb = Debouncer();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppServices.of(context).repo.setting(widget.keyName).then((v) {
      if (mounted) _c.text = v ?? widget.def;
    });
  }

  @override
  void dispose() {
    _deb.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: _c,
          minLines: widget.multiline ? 2 : 1,
          maxLines: widget.multiline ? 4 : 1,
          decoration: InputDecoration(labelText: widget.label),
          onChanged: (v) => _deb(() => AppServices.of(context).repo.setSetting(widget.keyName, v)),
        ),
      );
}

class _BrandingPage extends StatefulWidget {
  const _BrandingPage();
  @override
  State<_BrandingPage> createState() => _BrandingPageState();
}

class _BrandingPageState extends State<_BrandingPage> {
  String? _logo;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppServices.of(context).repo.setting('branding.companyLogoSha').then((v) => mounted ? setState(() => _logo = v) : null);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    const colors = [0xFF0B1F3A, 0xFF1A73E8, 0xFF0F766E, 0xFF7C3AED, 0xFFB91C1C, 0xFF374151];
    return Scaffold(
      appBar: AppBar(title: Text(tr('Identité visuelle des rapports', 'Report branding'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _SettingField('branding.companyName', tr('Raison sociale', 'Company name'), def: 'WHITE-TEK Engineering & Consulting'),
        _SettingField('branding.companyAddress', tr('Adresse / coordonnées', 'Address / contact'), multiline: true),
        _SettingField('branding.confidentiality', tr('Mention de confidentialité par défaut', 'Default confidentiality notice'), def: 'Document confidentiel — diffusion restreinte'),
        const SizedBox(height: 8),
        Text(tr('Couleur principale', 'Primary colour')),
        Wrap(spacing: 8, children: [
          for (final c in colors)
            InkWell(
              onTap: () {
                s.prefs.primary.value = c;
                s.repo.setSetting('branding.primaryColor', '$c');
                setState(() {});
              },
              child: CircleAvatar(backgroundColor: Color(c), child: s.prefs.primary.value == c ? const Icon(Icons.check, color: Colors.white) : null),
            ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          if (_logo != null && _logo!.isNotEmpty)
            FutureBuilder<Uint8List?>(future: s.media.bytes(_logo!), builder: (c, b) => b.data == null ? const SizedBox.shrink() : Image.memory(b.data!, height: 64)),
          const SizedBox(width: 12),
          FilledButton.tonalIcon(
            onPressed: () async {
              final f = await pickOneFile(extensions: const ['png', 'jpg', 'jpeg']);
              if (f == null) return;
              final sha = await s.media.put(f.$2, f.$1);
              await s.repo.setSetting('branding.companyLogoSha', sha);
              setState(() => _logo = sha);
            },
            icon: const Icon(Icons.image_outlined),
            label: Text(tr('Logo de l\'entreprise', 'Company logo')),
          ),
        ]),
      ]),
    );
  }
}

class _SecurityPage extends StatefulWidget {
  const _SecurityPage();
  @override
  State<_SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<_SecurityPage> {
  List<UserRow> _users = [];
  int _lock = 5;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final s = AppServices.of(context);
    _users = await s.security.users();
    _lock = s.security.autoLock.inMinutes;
    if (mounted) setState(() {});
  }

  Future<String?> _askPin(BuildContext context) async {
    final pin = await promptText(context, tr('Nouveau code PIN (6 à 8 chiffres)', 'New PIN (6 to 8 digits)'), obscure: true);
    if (pin == null) return null;
    final err = SecurityService.validatePin(pin);
    if (err != null) {
      if (context.mounted) toast(context, err, error: true);
      return null;
    }
    return pin;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final admin = s.security.can(Perm.admin);
    final me = s.security.current.value!;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Sécurité et utilisateurs', 'Security & users'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SectionCard(
          title: tr('Mon compte', 'My account'),
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.pin_outlined),
              title: Text(tr('Changer mon code PIN', 'Change my PIN')),
              onTap: () async {
                final pin = await _askPin(context);
                if (pin != null) {
                  await s.security.changePin(me.id, pin);
                  if (context.mounted) toast(context, tr('Code PIN modifié', 'PIN changed'));
                }
              },
            ),
            SwitchListTile(
              value: _users.firstWhere((u) => u.id == me.id, orElse: () => me).biometric,
              title: Text(tr('Déverrouillage biométrique (Face ID / Touch ID / Windows Hello)', 'Biometric unlock (Face ID / Touch ID / Windows Hello)')),
              onChanged: (v) async {
                await s.security.setBiometric(me.id, v);
                await _load();
              },
            ),
          ]),
        ),
        SectionCard(
          title: tr('Verrouillage automatique', 'Auto-lock'),
          child: DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: [1, 2, 5, 10, 15, 30, 0].contains(_lock) ? _lock : 5,
            items: [for (final m in [1, 2, 5, 10, 15, 30, 0]) DropdownMenuItem(value: m, child: Text(m == 0 ? tr('Jamais (déconseillé)', 'Never (not recommended)') : '$m min'))],
            onChanged: admin
                ? (v) async {
                    s.security.autoLock = Duration(minutes: v!);
                    await s.repo.setSetting('security.autoLockMinutes', '$v');
                    s.security.touch();
                    setState(() => _lock = v);
                  }
                : null,
          ),
        ),
        if (admin)
          SectionCard(
            title: tr('Utilisateurs de cet appareil', 'Users on this device'),
            actions: [
              IconButton(
                icon: const Icon(Icons.person_add_alt),
                onPressed: () async {
                  final name = await promptText(context, tr('Nom et prénom', 'Full name'));
                  if (name == null || name.trim().isEmpty || !context.mounted) return;
                  final role = await showDialog<String>(context: context, builder: (c) => SimpleDialog(title: Text(tr('Rôle', 'Role')), children: [for (final r in roles) SimpleDialogOption(onPressed: () => Navigator.pop(c, r.code), child: Text(r.label))]));
                  if (role == null || !context.mounted) return;
                  final pin = await _askPin(context);
                  if (pin == null) return;
                  await s.security.createUser(name.trim(), role, pin);
                  await _load();
                },
              ),
            ],
            child: Column(children: [
              for (final u in _users)
                ListTile(
                  leading: CircleAvatar(child: Text(u.initials)),
                  title: Text(u.name),
                  subtitle: Text(optLabel(roles, u.role)),
                  trailing: u.id == me.id
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'pin') {
                              final pin = await _askPin(context);
                              if (pin != null) await s.security.changePin(u.id, pin);
                            } else if (v == 'off') {
                              if (context.mounted && await confirm(context, tr('Désactiver', 'Deactivate'), u.name, danger: true)) await s.security.deactivate(u.id);
                            } else {
                              await s.security.updateRole(u.id, v);
                            }
                            await _load();
                          },
                          itemBuilder: (c) => [
                            for (final r in roles) PopupMenuItem(value: r.code, child: Text('${tr('Rôle', 'Role')} : ${r.label}')),
                            PopupMenuItem(value: 'pin', child: Text(tr('Réinitialiser le PIN', 'Reset PIN'))),
                            PopupMenuItem(value: 'off', child: Text(tr('Désactiver', 'Deactivate'))),
                          ],
                        ),
                ),
              const SizedBox(height: 8),
              Text(
                tr('Rôles : Administrateur (tout), Ingénieur (saisie, rapports, diffusion), Technicien (saisie terrain), Vérificateur (vérification des rapports), Approbateur (approbation, diffusion), Lecteur (consultation).',
                    'Roles: Administrator (all), Engineer (entry, reports, issue), Technician (field entry), Checker (report check), Approver (approval, issue), Reader (read-only).'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ]),
          ),
      ]),
    );
  }
}

class _SyncPrefsPage extends StatefulWidget {
  const _SyncPrefsPage();
  @override
  State<_SyncPrefsPage> createState() => _SyncPrefsPageState();
}

class _SyncPrefsPageState extends State<_SyncPrefsPage> {
  final _v = <String, bool>{};
  static const _keys = ['photo.gps', 'sync.remoteEnabled', 'sync.hostAutoStart', 'sync.autoOnOpen'];
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repo = AppServices.of(context).repo;
    for (final k in _keys) {
      repo.setting(k).then((v) => mounted ? setState(() => _v[k] = v == 'true') : null);
    }
  }

  Future<void> _set(String k, bool v) async {
    final s = AppServices.of(context);
    await s.repo.setSetting(k, '$v');
    if (k == 'sync.remoteEnabled') s.client.allowRemote = v;
    setState(() => _v[k] = v);
  }

  @override
  Widget build(BuildContext context) {
    final admin = AppServices.of(context).security.can(Perm.admin);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Synchronisation et photos', 'Sync & photos'))),
      body: ListView(children: [
        SwitchListTile(
          value: _v['photo.gps'] ?? false,
          onChanged: (v) => _set('photo.gps', v),
          title: Text(tr('Enregistrer la position GPS des photos', 'Record GPS position of photos')),
          subtitle: Text(tr('Désactivé par défaut. L\'autorisation de localisation est demandée au système.', 'Off by default. Location permission is requested from the system.')),
        ),
        SwitchListTile(
          value: _v['sync.hostAutoStart'] ?? false,
          onChanged: (v) => _set('sync.hostAutoStart', v),
          title: Text(tr('Démarrer l\'hôte de synchronisation à l\'ouverture (PC)', 'Start sync host at launch (PC)')),
        ),
        SwitchListTile(
          value: _v['sync.autoOnOpen'] ?? false,
          onChanged: (v) => _set('sync.autoOnOpen', v),
          title: Text(tr('Synchroniser automatiquement au déverrouillage (iPad / iPhone)', 'Sync automatically on unlock (iPad / iPhone)')),
        ),
        SwitchListTile(
          value: _v['sync.remoteEnabled'] ?? false,
          onChanged: admin ? (v) => _set('sync.remoteEnabled', v) : null,
          title: Text(tr('Autoriser la synchronisation distante (administrateur)', 'Allow remote sync (administrator)')),
          subtitle: Text(tr('Uniquement vers un serveur DiVisit en HTTPS, derrière un reverse-proxy ou un VPN. Désactivé par défaut.', 'Only to a DiVisit server over HTTPS, behind a reverse proxy or VPN. Off by default.')),
        ),
      ]),
    );
  }
}

class _BackupPage extends StatefulWidget {
  const _BackupPage();
  @override
  State<_BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<_BackupPage> {
  List<BackupInfo> _hist = [];
  bool _auto = false;
  String _dir = '';
  bool _hasPwd = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final s = AppServices.of(context);
    _hist = await s.backup.history();
    _auto = await s.repo.setting('backup.auto') == 'true';
    _dir = await s.repo.setting('backup.dir') ?? p.join(s.dataDir?.path ?? '', 'backups');
    _hasPwd = await s.backupPassword() != null;
    if (mounted) setState(() {});
  }

  Future<void> _create() async {
    final s = AppServices.of(context);
    final pwd = await s.backupPassword();
    final dir = isMobilePlatform ? Directory(p.join((await getTemporaryDirectory()).path, 'backups')) : Directory(_dir);
    if (!mounted) return;
    final progress = ValueNotifier<double>(0);
    final info = await runBusy(context, tr('Sauvegarde en cours…', 'Backing up…'), () => s.backup.create(dir, password: pwd, onProgress: (v) => progress.value = v));
    if (info == null || !mounted) return;
    toast(context, '${tr('Sauvegarde créée', 'Backup created')} : ${fmtBytes(info.size)}${info.encrypted ? '' : tr(' (NON chiffrée)', ' (NOT encrypted)')}');
    if (isMobilePlatform) await saveOrShare(context, p.basename(info.path), await File(info.path).readAsBytes());
    await _load();
  }

  Future<String?> _askPassword() async {
    final pwd = await promptText(context, tr('Mot de passe de la sauvegarde (vide si non chiffrée)', 'Backup password (empty if not encrypted)'), obscure: true);
    return pwd == null ? null : (pwd.isEmpty ? '' : pwd);
  }

  Future<void> _verify() async {
    final s = AppServices.of(context);
    final path = await pickFilePath(extensions: const ['dvbak']);
    if (path == null || !mounted) return;
    final pwd = await _askPassword();
    if (pwd == null || !mounted) return;
    final r = await runBusy(context, tr('Vérification…', 'Verifying…'), () => s.backup.verify(path, password: pwd.isEmpty ? null : pwd));
    if (r != null && mounted) {
      await showDialog<void>(context: context, builder: (c) => AlertDialog(title: Text(r.ok ? tr('Sauvegarde intègre', 'Backup is valid') : tr('Sauvegarde invalide', 'Backup is invalid')), content: Text('${r.checked} ${tr('fichiers contrôlés (SHA-256)', 'files checked (SHA-256)')}${r.errors.isEmpty ? '' : '\n${r.errors.take(10).join('\n')}'}'), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))]));
    }
  }

  Future<void> _restoreProject() async {
    final s = AppServices.of(context);
    final path = await pickFilePath(extensions: const ['dvbak']);
    if (path == null || !mounted) return;
    final pwd = await _askPassword();
    if (pwd == null || !mounted) return;
    final projects = await runBusy(context, tr('Lecture…', 'Reading…'), () => s.backup.projectsIn(path, password: pwd.isEmpty ? null : pwd));
    if (projects == null || !mounted) return;
    final pick = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: Text(tr('Projet à restaurer', 'Project to restore')), children: [for (final (id, name) in projects) SimpleDialogOption(onPressed: () => Navigator.pop(c, id), child: Text(name))]),
    );
    if (pick == null || !mounted) return;
    final r = await runBusy(context, tr('Restauration du projet…', 'Restoring project…'), () => s.backup.restoreProject(path, pick, password: pwd.isEmpty ? null : pwd));
    if (r != null && mounted) toast(context, '${r.applied} ${tr('éléments restaurés', 'items restored')}, ${r.conflicts} ${tr('conflits', 'conflicts')}, ${r.files} ${tr('fichiers', 'files')}');
  }

  Future<void> _restoreFull() async {
    final s = AppServices.of(context);
    final path = await pickFilePath(extensions: const ['dvbak']);
    if (path == null || !mounted) return;
    if (!await confirm(context, tr('Restauration complète', 'Full restore'), tr('Toutes les données de cet appareil seront remplacées par la sauvegarde au prochain démarrage. Une copie de sécurité de la base actuelle est conservée.', 'All data on this device will be replaced by the backup at next start. A safety copy of the current database is kept.'), danger: true)) return;
    if (!mounted) return;
    final pwd = await _askPassword();
    if (pwd == null || !mounted) return;
    final ok = await runBusy(context, tr('Préparation de la restauration…', 'Preparing restore…'), () async {
      await s.backup.stageFullRestore(path, password: pwd.isEmpty ? null : pwd);
      return true;
    });
    if (ok == true && mounted) {
      await showDialog<void>(context: context, builder: (c) => AlertDialog(title: Text(tr('Redémarrage nécessaire', 'Restart required')), content: Text(tr('Fermez puis rouvrez l\'application pour appliquer la restauration.', 'Close and reopen the app to apply the restore.')), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Sauvegarde et restauration', 'Backup & restore'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          color: kOrange.withValues(alpha: 0.1),
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(tr('Ne synchronisez jamais le dossier de données de DiVisit via OneDrive/SharePoint.', 'Never sync the DiVisit data folder through OneDrive/SharePoint.')),
            subtitle: Text(tr('Placez plutôt le dossier des sauvegardes (.dvbak) dans OneDrive : ce sont des fichiers fermés et cohérents.', 'Put the backup folder (.dvbak) in OneDrive instead: they are closed, consistent files.')),
          ),
        ),
        SectionCard(
          title: tr('Sauvegarde', 'Backup'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_hasPwd ? Icons.lock : Icons.lock_open, color: _hasPwd ? kGreen : kOrange),
              title: Text(_hasPwd ? tr('Sauvegardes chiffrées (AES-256-GCM)', 'Encrypted backups (AES-256-GCM)') : tr('Aucun mot de passe : sauvegardes non chiffrées', 'No password: backups are not encrypted')),
              trailing: TextButton(
                onPressed: () async {
                  final pwd = await promptText(context, tr('Mot de passe des sauvegardes (12 caractères min., vide pour supprimer)', 'Backup password (12+ chars, empty to remove)'), obscure: true);
                  if (pwd == null) return;
                  if (pwd.isNotEmpty && pwd.length < 12) {
                    if (context.mounted) toast(context, tr('12 caractères minimum.', '12 characters minimum.'), error: true);
                    return;
                  }
                  pwd.isEmpty ? await s.keys.delete('backup_password') : await s.keys.write('backup_password', Uint8List.fromList(utf8.encode(pwd)));
                  await _load();
                  if (context.mounted && pwd.isNotEmpty) toast(context, tr('Conservez ce mot de passe en lieu sûr : sans lui, la restauration est impossible.', 'Keep this password safe: without it, restore is impossible.'));
                },
                child: Text(tr('Définir', 'Set')),
              ),
            ),
            if (!isMobilePlatform)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.folder_outlined),
                title: Text(tr('Dossier des sauvegardes', 'Backup folder')),
                subtitle: Text(_dir),
                trailing: TextButton(
                  onPressed: () async {
                    final d = await pickDirectory();
                    if (d != null) {
                      await s.repo.setSetting('backup.dir', d);
                      await _load();
                    }
                  },
                  child: Text(tr('Changer', 'Change')),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _auto,
              onChanged: isMobilePlatform
                  ? null
                  : (v) async {
                      await s.repo.setSetting('backup.auto', '$v');
                      await _load();
                    },
              title: Text(tr('Sauvegarde automatique quotidienne (10 dernières conservées)', 'Daily automatic backup (last 10 kept)')),
            ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(onPressed: _create, icon: const Icon(Icons.backup), label: Text(tr('Sauvegarder maintenant', 'Back up now'))),
              OutlinedButton.icon(onPressed: _verify, icon: const Icon(Icons.verified_outlined), label: Text(tr('Vérifier une sauvegarde', 'Verify a backup'))),
            ]),
          ]),
        ),
        SectionCard(
          title: tr('Restauration', 'Restore'),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: _restoreProject, icon: const Icon(Icons.folder_open), label: Text(tr('Restaurer un projet', 'Restore a project'))),
            OutlinedButton.icon(onPressed: _restoreFull, icon: const Icon(Icons.settings_backup_restore), label: Text(tr('Restauration complète', 'Full restore'))),
          ]),
        ),
        SectionCard(
          title: tr('Historique', 'History'),
          child: Column(children: [
            if (_hist.isEmpty) Text(tr('Aucune sauvegarde.', 'No backup.')),
            for (final h in _hist.reversed)
              ListTile(
                dense: true,
                leading: Icon(h.encrypted ? Icons.lock : Icons.lock_open),
                title: Text(fmtDateTime(h.createdAt)),
                subtitle: Text('${p.basename(h.path)} · ${fmtBytes(h.size)} · ${h.entities} ${tr('éléments', 'items')} · ${h.files} ${tr('fichiers', 'files')}'),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _AiPage extends StatefulWidget {
  const _AiPage();
  @override
  State<_AiPage> createState() => _AiPageState();
}

class _AiPageState extends State<_AiPage> {
  AiConfig? _c;
  final _url = TextEditingController();
  final _model = TextEditingController();
  final _key = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppServices.of(context).ai.config().then((c) {
      if (!mounted) return;
      setState(() => _c = c);
      _url.text = c.baseUrl;
      _model.text = c.model;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final c = _c;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Assistance IA (facultative)', 'AI assistance (optional)'))),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(
                tr('L\'IA est désactivée par défaut. Chaque envoi demande votre accord explicite et chaque proposition doit être relue et validée. L\'IA ne déclare jamais une installation conforme et ne doit rien inventer.',
                    'AI is off by default. Each request asks for explicit consent and every suggestion must be reviewed. AI never declares compliance and must not invent anything.'),
              ),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: c.enabled, onChanged: (v) => setState(() => c.enabled = v), title: Text(tr('Activer l\'assistance IA', 'Enable AI assistance'))),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: c.provider,
                decoration: InputDecoration(labelText: tr('Fournisseur', 'Provider')),
                items: [
                  DropdownMenuItem(value: 'anthropic', child: Text(tr('API Anthropic (Claude)', 'Anthropic API (Claude)'))),
                  DropdownMenuItem(value: 'openai_compatible', child: Text(tr('Serveur local compatible OpenAI (Ollama, LM Studio…)', 'Local OpenAI-compatible server (Ollama, LM Studio…)'))),
                ],
                onChanged: (v) => setState(() {
                  c.provider = v!;
                  if (v == 'anthropic') {
                    _url.text = 'https://api.anthropic.com';
                    _model.text = 'claude-opus-5-5';
                  } else {
                    _url.text = 'http://127.0.0.1:11434';
                    _model.text = '';
                  }
                }),
              ),
              TextField(controller: _url, decoration: InputDecoration(labelText: tr('Adresse du service', 'Service URL'))),
              TextField(controller: _model, decoration: InputDecoration(labelText: tr('Modèle', 'Model'))),
              TextField(controller: _key, obscureText: true, decoration: InputDecoration(labelText: tr('Clé d\'API (stockée dans le coffre sécurisé ; laisser vide pour ne pas changer)', 'API key (stored in secure storage; leave empty to keep)'))),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: c.localOnly, onChanged: (v) => setState(() => c.localOnly = v), title: Text(tr('N\'autoriser qu\'un serveur IA du réseau local', 'Only allow a local-network AI server'))),
              const SizedBox(height: 12),
              Row(children: [
                FilledButton(
                  onPressed: () async {
                    c.baseUrl = _url.text.trim();
                    c.model = _model.text.trim();
                    await s.ai.save(c, apiKey: _key.text.isEmpty ? null : _key.text.trim());
                    _key.clear();
                    if (context.mounted) toast(context, tr('Configuration enregistrée', 'Settings saved'));
                  },
                  child: Text(tr('Enregistrer', 'Save')),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () async {
                    await s.ai.save(c, apiKey: '');
                    if (context.mounted) toast(context, tr('Clé supprimée', 'Key deleted'));
                  },
                  child: Text(tr('Supprimer la clé', 'Delete key')),
                ),
              ]),
            ]),
    );
  }
}

class _DemoPage extends StatelessWidget {
  const _DemoPage();
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Données de démonstration', 'Demo data'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr(
            'Le scénario « DC-2027-001 — Visite technique Data Center » crée un client, un projet, 5 locaux, une visite avec contrôles, une photo, une mesure et une réserve. TOUTES ces données sont fictives et signalées comme telles (bandeau, mention « DONNÉES FICTIVES » dans les rapports).',
            'The "DC-2027-001 — Data Center technical visit" scenario creates a client, a project, 5 rooms, a visit with checks, a photo, a measurement and a punch item. ALL of it is fictitious and labelled as such.')),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: s.security.can(Perm.edit)
              ? () async {
                  if ((await s.repo.list(type: 'project')).any((p) => p.b('demo'))) {
                    if (context.mounted) toast(context, tr('Le projet de démonstration existe déjà.', 'The demo project already exists.'));
                    return;
                  }
                  if (!context.mounted) return;
                  final v = await runBusy(context, tr('Création du scénario…', 'Creating scenario…'), () async {
                    final seeder = DemoSeeder(s.repo, s.media);
                    // Une seule transaction : les écrans ne se rafraîchissent qu'une fois.
                    return s.repo.db.transaction(() async {
                      final visit = await seeder.seed();
                      await seeder.fieldWork(visit, deviceLabel: s.deviceName);
                      return visit;
                    });
                  });
                  if (v != null && context.mounted) await openEntity(context, v);
                }
              : null,
          icon: const Icon(Icons.play_circle_outline),
          label: Text(tr('Charger le scénario de démonstration', 'Load demo scenario')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: s.security.can(Perm.delete)
              ? () async {
                  if (!await confirm(context, tr('Supprimer la démonstration', 'Delete demo'), tr('Placer le client et le projet fictifs dans la corbeille ?', 'Move the fictitious client and project to the trash?'), danger: true)) return;
                  for (final t in ['project', 'client']) {
                    for (final e in (await s.repo.list(type: t)).where((e) => e.b('demo'))) {
                      await s.repo.softDelete(e.id);
                    }
                  }
                  if (context.mounted) toast(context, tr('Données de démonstration supprimées', 'Demo data deleted'));
                }
              : null,
          icon: const Icon(Icons.delete_sweep_outlined),
          label: Text(tr('Supprimer les données de démonstration', 'Delete demo data')),
        ),
      ]),
    );
  }
}

class _AuditPage extends StatelessWidget {
  const _AuditPage();
  @override
  Widget build(BuildContext context) {
    final db = AppServices.of(context).repo.db;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Journal des opérations', 'Audit log'))),
      body: FutureBuilder<List<AuditRow>>(
        future: (db.select(db.auditLog)
              ..orderBy([(t) => OrderingTerm.desc(t.ts)])
              ..limit(1000))
            .get(),
        builder: (c, snap) => snap.data == null
            ? const Center(child: CircularProgressIndicator())
            : ListView.builder(
                itemCount: snap.data!.length,
                itemBuilder: (c, i) {
                  final a = snap.data![i];
                  return ListTile(dense: true, title: Text('${a.action} · ${a.entityType} · ${a.details}', maxLines: 2, overflow: TextOverflow.ellipsis), subtitle: Text('${fmtDateTime(a.ts)} · ${a.userName}'));
                },
              ),
      ),
    );
  }
}

class _TrashPage extends StatefulWidget {
  const _TrashPage();
  @override
  State<_TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<_TrashPage> {
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Corbeille', 'Trash')),
        actions: [
          if (s.security.can(Perm.admin))
            TextButton(
              onPressed: () async {
                if (!await confirm(context, tr('Vider la corbeille', 'Empty trash'), tr('Les éléments supprimés seront définitivement effacés de cet appareil. Ils restent présents sur les autres appareils sous forme de suppression synchronisée.', 'Deleted items will be permanently erased from this device.'), danger: true)) return;
                final n = await s.repo.purgeDeleted();
                if (context.mounted) toast(context, '$n ${tr('élément(s) effacé(s)', 'item(s) erased')}');
                setState(() {});
              },
              child: Text(tr('Vider', 'Empty')),
            ),
        ],
      ),
      body: LiveEntityList(
        stream: s.repo.watchList(includeDeleted: true).map((l) => l.where((e) => e.deleted && e.type != 'checkpoint' && e.type != 'capture_target').toList()),
        emptyIcon: Icons.delete_outline,
        emptyText: tr('Corbeille vide.', 'Trash is empty.'),
        itemBuilder: (c, e) => EntityTile(e, subtitle: '${typeLabel(e.type)} · ${fmtDateTime(e.updatedAt)}', trailing: TextButton(onPressed: () => s.repo.restore(e.id), child: Text(tr('Restaurer', 'Restore')))),
      ),
    );
  }
}
