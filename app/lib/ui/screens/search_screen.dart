import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/schema.dart';
import '../nav.dart';
import '../widgets/common.dart';
import 'dashboard_screen.dart';

/// Recherche globale (références, titres, contenus).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _deb = Debouncer(const Duration(milliseconds: 300));
  List<Entity> _res = [];
  String _q = '';

  @override
  void dispose() {
    _deb.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: InputDecoration(hintText: tr('Rechercher projet, local, équipement, réserve, photo…', 'Search project, room, equipment, punch item, photo…'), border: InputBorder.none),
          onChanged: (v) => _deb(() async {
            _q = v.trim();
            final r = _q.length < 2 ? <Entity>[] : await s.repo.search(_q);
            if (mounted) setState(() => _res = r.where((e) => e.type != 'capture_target').toList());
          }),
        ),
      ),
      body: _res.isEmpty
          ? EmptyState(Icons.search, _q.length < 2 ? tr('Saisissez au moins 2 caractères.', 'Type at least 2 characters.') : tr('Aucun résultat.', 'No result.'))
          : ListView.separated(
              itemCount: _res.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (c, i) {
                final e = _res[i];
                return ListTile(
                  leading: Icon(typeIcon(e.type)),
                  title: Text([if (e.ref.isNotEmpty) e.ref, e.title].join(' — '), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(typeDef(e.type).label),
                  onTap: () => openEntity(c, e),
                );
              },
            ),
    );
  }
}
