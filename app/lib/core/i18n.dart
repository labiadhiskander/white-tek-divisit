import 'package:flutter/foundation.dart';

/// Localisation légère : français par défaut, anglais disponible.
/// Les libellés sont écrits côte à côte (`tr('FR', 'EN')`) pour garantir que
/// chaque texte existe dans les deux langues.
class I18n {
  static final ValueNotifier<String> lang = ValueNotifier<String>('fr');
  static bool get isFr => lang.value != 'en';
}

String tr(String fr, String en) => I18n.isFr ? fr : en;
