import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:local_auth/local_auth.dart';

import '../app_services.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../data/db.dart';
import '../domain/options.dart';
import '../services/security/security_service.dart';
import 'screens/account_screens.dart';
import 'screens/anomalies_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/library_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sync_screen.dart';
import 'screens/visits_screen.dart';
import 'widgets/common.dart';

class DiVisitApp extends StatefulWidget {
  const DiVisitApp({super.key});
  @override
  State<DiVisitApp> createState() => _DiVisitAppState();
}

class _DiVisitAppState extends State<DiVisitApp> with WidgetsBindingObserver {
  late AppServices s;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_init) {
      s = AppServices.of(context);
      _init = true;
      WidgetsBinding.instance.addObserver(this);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Sur iPhone / iPad, l'application se verrouille en arrière-plan.
    if (state == AppLifecycleState.paused && isMobilePlatform && s.security.current.value != null) s.security.lock();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([s.prefs.themeMode, s.prefs.textScale, s.prefs.primary, s.prefs.accent, s.prefs.background, I18n.lang]),
      builder: (context, _) {
        final seed = Color(s.prefs.primary.value);
        return MaterialApp(
          title: 'WHITE-TEK DiVisit',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light, seed: seed, accent: Color(s.prefs.accent.value), background: Color(s.prefs.background.value)),
          darkTheme: buildTheme(Brightness.dark, seed: seed, accent: Color(s.prefs.accent.value)),
          themeMode: switch (s.prefs.themeMode.value) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system },
          locale: Locale(I18n.lang.value),
          supportedLocales: const [Locale('fr'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(s.prefs.textScale.value)),
            child: Listener(behavior: HitTestBehavior.translucent, onPointerDown: (_) => s.security.touch(), child: child!),
          ),
          home: const AuthGate(),
        );
      },
    );
  }
}

/// Barrière d'accès : premier lancement → création administrateur ; sinon écran de verrouillage.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool? _hasUsers;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _check();
  }

  Future<void> _check() async {
    if (kIsWeb) return;
    final h = await AppServices.of(context).security.hasUsers();
    if (mounted) setState(() => _hasUsers = h);
  }

  @override
  Widget build(BuildContext context) {
    final sec = AppServices.of(context).security;
    if (kIsWeb) return const WebAuthGate(home: HomeShell());
    if (_hasUsers == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_hasUsers == false) return FirstRunScreen(onDone: _check);
    return ValueListenableBuilder<bool>(
      valueListenable: sec.locked,
      builder: (context, locked, _) => locked ? const LockScreen() : const HomeShell(),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();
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

class FirstRunScreen extends StatefulWidget {
  final VoidCallback onDone;
  const FirstRunScreen({super.key, required this.onDone});
  @override
  State<FirstRunScreen> createState() => _FirstRunScreenState();
}

class _FirstRunScreenState extends State<FirstRunScreen> {
  final _name = TextEditingController();
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  String? _err;
  bool _busy = false;

  Future<void> _create() async {
    final s = AppServices.of(context);
    final v = SecurityService.validatePin(_pin.text);
    if (_name.text.trim().isEmpty) return setState(() => _err = tr('Indiquez un nom.', 'Enter a name.'));
    if (v != null) return setState(() => _err = v);
    if (_pin.text != _pin2.text) return setState(() => _err = tr('Les deux codes ne correspondent pas.', 'Codes do not match.'));
    setState(() => _busy = true);
    final u = await s.security.createUser(_name.text.trim(), 'admin', _pin.text);
    await s.security.loginWithPin(u.id, _pin.text);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const _Brand(),
                const SizedBox(height: 24),
                Text(tr('Premier démarrage : créez le compte administrateur de cet appareil.', 'First start: create the administrator account for this device.'), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextField(controller: _name, decoration: InputDecoration(labelText: tr('Nom et prénom', 'Full name'))),
                const SizedBox(height: 8),
                TextField(controller: _pin, obscureText: true, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 8, decoration: InputDecoration(labelText: tr('Code PIN (6 à 8 chiffres)', 'PIN (6 to 8 digits)'))),
                TextField(controller: _pin2, obscureText: true, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 8, decoration: InputDecoration(labelText: tr('Confirmer le code PIN', 'Confirm PIN'))),
                if (_err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_err!, style: const TextStyle(color: kRed))),
                const SizedBox(height: 16),
                FilledButton(onPressed: _busy ? null : _create, child: Text(tr('Créer le compte', 'Create account'))),
                const SizedBox(height: 12),
                Text(
                  tr('Les codes PIN sont stockés sous forme d\'empreinte (PBKDF2) et ne quittent jamais l\'appareil.', 'PINs are stored as hashes (PBKDF2) and never leave the device.'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ]),
            ),
          ),
        ),
      );
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  List<UserRow> _users = [];
  UserRow? _sel;
  final _pin = TextEditingController();
  String? _err;
  bool _bioAvailable = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final s = AppServices.of(context);
    final us = await s.security.users();
    var bio = false;
    if (isMobilePlatform || isDesktopPlatform) {
      try {
        bio = await LocalAuthentication().isDeviceSupported();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _users = us;
      _sel = s.security.current.value ?? (us.isNotEmpty ? us.first : null);
      _bioAvailable = bio;
    });
    if (_sel?.biometric == true && bio) _bio();
  }

  Future<void> _login() async {
    final s = AppServices.of(context);
    if (_sel == null) return;
    final r = await s.security.loginWithPin(_sel!.id, _pin.text);
    if (!r.ok && mounted) setState(() => _err = r.message);
    _pin.clear();
  }

  Future<void> _bio() async {
    final s = AppServices.of(context);
    try {
      final ok = await LocalAuthentication().authenticate(localizedReason: tr('Déverrouiller WHITE-TEK DiVisit', 'Unlock WHITE-TEK DiVisit'));
      if (ok && _sel != null) await s.security.loginWithBiometric(_sel!);
    } catch (e) {
      if (mounted) setState(() => _err = '${tr('Biométrie indisponible', 'Biometrics unavailable')} : $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const _Brand(),
                const SizedBox(height: 24),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _sel?.id,
                  decoration: InputDecoration(labelText: tr('Utilisateur', 'User')),
                  items: [for (final u in _users) DropdownMenuItem(value: u.id, child: Text('${u.name} — ${optLabel(roles, u.role)}'))],
                  onChanged: (v) => setState(() => _sel = _users.firstWhere((u) => u.id == v)),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _pin,
                  obscureText: true,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 8,
                  decoration: InputDecoration(labelText: tr('Code PIN', 'PIN')),
                  onSubmitted: (_) => _login(),
                ),
                if (_err != null) Text(_err!, style: const TextStyle(color: kRed)),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _login, icon: const Icon(Icons.lock_open), label: Text(tr('Déverrouiller', 'Unlock'))),
                if (_bioAvailable && _sel?.biometric == true) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: _bio, icon: const Icon(Icons.fingerprint), label: Text(tr('Face ID / Touch ID / Windows Hello', 'Face ID / Touch ID / Windows Hello'))),
                ],
              ]),
            ),
          ),
        ),
      );
}

class _Dest {
  final IconData icon;
  final String fr, en;
  final Widget Function() page;
  final Perm? perm;
  const _Dest(this.icon, this.fr, this.en, this.page, [this.perm]);
}

final _dests = <_Dest>[
  _Dest(Icons.dashboard_outlined, 'Tableau de bord', 'Dashboard', () => const DashboardScreen()),
  _Dest(Icons.business_outlined, 'Clients & projets', 'Clients & projects', () => const ProjectsScreen()),
  _Dest(Icons.assignment_outlined, 'Visites', 'Visits', () => const VisitsScreen()),
  _Dest(Icons.report_problem_outlined, 'Réserves', 'Punch list', () => const AnomaliesScreen()),
  _Dest(Icons.library_books_outlined, 'Bibliothèque', 'Library', () => const LibraryScreen()),
  _Dest(Icons.sync, 'Synchronisation', 'Sync', () => const SyncScreen(), Perm.sync),
  _Dest(Icons.settings_outlined, 'Paramètres', 'Settings', () => const SettingsScreen()),
];

/// Coquille principale : rail de navigation (PC / iPad) ou barre inférieure (iPhone).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  static final selected = ValueNotifier<int>(0);
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _navKeys = List.generate(_dests.length, (_) => GlobalKey<NavigatorState>());
  Timer? _autoBackup;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _autoBackup = Timer(const Duration(seconds: 20), _maybeBackup);
    WidgetsBinding.instance.addPostFrameCallback((_) => _startup());
  }

  /// Démarrage de l'hôte (PC) et synchronisation silencieuse (iPad / iPhone) selon les paramètres.
  Future<void> _startup() async {
    if (!mounted) return;
    final s = AppServices.of(context);
    try {
      if (isDesktopPlatform && await s.repo.setting('sync.hostAutoStart') == 'true' && !s.host.running) await s.host.start();
      // Compte en ligne connecté (PC / iPad) : synchronisation automatique toutes les 2 minutes.
      if (!kIsWeb && await s.account.peer() != null && s.security.can(Perm.sync)) s.account.startAutoSync(every: const Duration(minutes: 2));
      if (await s.repo.setting('sync.autoOnOpen') == 'true' && s.security.can(Perm.sync)) {
        final peers = await s.repo.db.select(s.repo.db.syncPeers).get();
        for (final p in peers.where((p) => p.enabled)) {
          final r = await s.client.sync(p);
          s.syncStatus.value = '${fmtDateTime(DateTime.now().toUtc().millisecondsSinceEpoch)} — $r';
        }
      }
    } catch (e) {
      s.syncStatus.value = '${tr('Synchronisation automatique impossible', 'Automatic sync failed')} : $e';
    }
  }

  Future<void> _maybeBackup() async {
    if (!mounted) return;
    final s = AppServices.of(context);
    try {
      await s.backup.autoBackupIfDue(password: await s.backupPassword());
    } catch (_) {/* consigné dans l'historique de sauvegarde */}
  }

  @override
  void dispose() {
    _autoBackup?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: HomeShell.selected,
      builder: (context, idx, _) {
        final dests = [for (final d in _dests) if (d.perm == null || s.security.can(d.perm!)) d];
        final i = idx.clamp(0, dests.length - 1);
        final body = IndexedStack(
          index: i,
          children: [
            for (var k = 0; k < dests.length; k++)
              Navigator(
                key: _navKeys[_dests.indexOf(dests[k])],
                onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => dests[k].page()),
              ),
          ],
        );
        void go(int v) {
          if (v == i) {
            _navKeys[_dests.indexOf(dests[v])].currentState?.popUntil((r) => r.isFirst);
          } else {
            HomeShell.selected.value = v;
          }
        }

        final user = s.security.current.value;
        final topActions = [
          IconButton(tooltip: tr('Recherche', 'Search'), icon: const Icon(Icons.search), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()))),
          IconButton(tooltip: tr('Verrouiller', 'Lock'), icon: const Icon(Icons.lock_outline), onPressed: s.security.lock),
        ];
        if (isWide(context) || (isMedium(context) && MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height)) {
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                extended: MediaQuery.sizeOf(context).width >= 1280,
                selectedIndex: i,
                onDestinationSelected: go,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: WtColors.navy, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.fact_check_outlined, color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    ...topActions,
                  ]),
                ),
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Tooltip(message: '${user?.name ?? ''} — ${optLabel(roles, user?.role)}', child: CircleAvatar(child: Text(user?.initials ?? '?'))),
                    ),
                  ),
                ),
                destinations: [for (final d in dests) NavigationRailDestination(icon: Icon(d.icon), label: Text(tr(d.fr, d.en)))],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ]),
          );
        }
        // iPhone : 5 entrées max dans la barre ; le reste via « Plus ».
        const maxBar = 4;
        final barIdx = i < maxBar ? i : maxBar;
        return Scaffold(
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: barIdx,
            labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
            onDestinationSelected: (v) async {
              if (v < maxBar) return go(v);
              final pick = await showModalBottomSheet<int>(
                context: context,
                builder: (c) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (var k = maxBar; k < dests.length; k++)
                      ListTile(leading: Icon(dests[k].icon), title: Text(tr(dests[k].fr, dests[k].en)), onTap: () => Navigator.pop(c, k)),
                    ListTile(leading: const Icon(Icons.search), title: Text(tr('Recherche', 'Search')), onTap: () => Navigator.pop(c, -1)),
                    ListTile(leading: const Icon(Icons.lock_outline), title: Text(tr('Verrouiller', 'Lock')), onTap: () => Navigator.pop(c, -2)),
                  ]),
                ),
              );
              if (pick == null) return;
              if (pick == -1) {
                if (context.mounted) await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()));
                return;
              }
              if (pick == -2) return s.security.lock();
              go(pick);
            },
            destinations: [
              for (var k = 0; k < maxBar && k < dests.length; k++) NavigationDestination(icon: Icon(dests[k].icon), label: tr(dests[k].fr, dests[k].en)),
              if (dests.length > maxBar) NavigationDestination(icon: const Icon(Icons.more_horiz), label: i >= maxBar ? tr(dests[i].fr, dests[i].en) : tr('Plus', 'More')),
            ],
          ),
        );
      },
    );
  }
}
