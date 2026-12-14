import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../domain/options.dart';

/// Largeur à partir de laquelle on affiche une mise en page « tablette / PC ».
bool isWide(BuildContext c) => MediaQuery.sizeOf(c).width >= 900;
bool isMedium(BuildContext c) => MediaQuery.sizeOf(c).width >= 600;

class StatusChip extends StatelessWidget {
  final List<Opt> options;
  final String? code;
  final bool dense;
  const StatusChip(this.options, this.code, {super.key, this.dense = true});
  @override
  Widget build(BuildContext context) {
    if (code == null || code!.isEmpty) return const SizedBox.shrink();
    final c = optColor(options, code) ?? Colors.grey;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 10, vertical: dense ? 2 : 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6), border: Border.all(color: c.withValues(alpha: 0.5))),
      child: Text(optLabel(options, code), style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: dense ? 11.5 : 13), overflow: TextOverflow.ellipsis),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const EmptyState(this.icon, this.text, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;
  final IconData? icon;
  const SectionCard({super.key, required this.title, required this.child, this.actions = const [], this.icon});
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (icon != null) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary)),
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
              ...actions,
            ]),
            const SizedBox(height: 8),
            child,
          ]),
        ),
      );
}

Future<bool> confirm(BuildContext context, String title, String message, {String? ok, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: kRed) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok ?? tr('Confirmer', 'Confirm')),
        ),
      ],
    ),
  );
  return r == true;
}

Future<String?> promptText(BuildContext context, String title, {String initial = '', String? hint, bool multiline = false, bool obscure = false}) async {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 480,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: obscure,
          minLines: multiline ? 3 : 1,
          maxLines: multiline ? 8 : 1,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: multiline ? null : (v) => Navigator.pop(c, v),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Annuler', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('OK')),
      ],
    ),
  );
}

void toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? kRed : null, behavior: SnackBarBehavior.floating));
}

/// Exécute une action asynchrone avec indicateur et message d'erreur.
Future<T?> runBusy<T>(BuildContext context, String label, Future<T> Function() task) async {
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(content: Row(children: [const CircularProgressIndicator(), const SizedBox(width: 20), Expanded(child: Text(label))])),
    ),
  );
  try {
    final r = await task();
    nav.pop();
    return r;
  } catch (e) {
    nav.pop();
    if (context.mounted) toast(context, '${tr('Erreur', 'Error')} : $e', error: true);
    return null;
  }
}

class Debouncer {
  final Duration delay;
  Timer? _t;
  Debouncer([this.delay = const Duration(milliseconds: 600)]);
  void call(VoidCallback f) {
    _t?.cancel();
    _t = Timer(delay, f);
  }

  void flush(VoidCallback f) {
    if (_t?.isActive ?? false) {
      _t!.cancel();
      f();
    }
  }

  void dispose() => _t?.cancel();
}

class KpiTile extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color? color;
  final VoidCallback? onTap;
  const KpiTile(this.label, this.value, this.icon, {super.key, this.color, this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(backgroundColor: c.withValues(alpha: 0.12), child: Icon(icon, color: c)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$value', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: c)),
                Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

String fmtDateTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String t(int v) => v.toString().padLeft(2, '0');
  return '${t(d.day)}/${t(d.month)}/${d.year} ${t(d.hour)}:${t(d.minute)}';
}

String fmtIsoDate(String iso) {
  if (iso.length >= 10 && iso[4] == '-') return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
  return iso;
}

String fmtBytes(int b) {
  if (b < 1024) return '$b o';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} Ko';
  if (b < 1024 * 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} Mo';
  return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} Go';
}
