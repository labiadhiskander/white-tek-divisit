import 'package:archive/archive.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import 'common.dart';

/// Nettoie un nom de fichier (caractères interdits sous Windows / iOS).
String safeFileName(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), '_').trim();

/// Enregistre un fichier produit par l'application :
/// - PC : boîte de dialogue « Enregistrer sous » ;
/// - iPad / iPhone : feuille de partage (Fichiers, AirDrop, Mail…).
/// Aucun envoi automatique vers un service externe : l'utilisateur choisit la destination.
Future<void> saveOrShare(BuildContext context, String fileName, Uint8List bytes, {String mime = 'application/octet-stream'}) async {
  final name = safeFileName(fileName);
  try {
    if (isMobilePlatform) {
      final dir = await getTemporaryDirectory();
      final f = File(p.join(dir.path, 'export', name));
      await f.parent.create(recursive: true);
      await f.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: mime)], subject: name));
    } else {
      final uri = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mime, dialogTitle: tr('Enregistrer sous', 'Save as'));
      if (uri != null && context.mounted) toast(context, '${tr('Fichier enregistré', 'File saved')} : ${uri.scheme == 'file' ? uri.toFilePath() : name}');
    }
  } catch (e) {
    if (context.mounted) toast(context, '${tr('Enregistrement impossible', 'Could not save')} : $e', error: true);
  }
}

/// Sélection d'un fichier unique. Retourne (nom, octets) ou null.
Future<(String, Uint8List)?> pickOneFile({List<String>? extensions}) async {
  final files = await FilePicker.pickFiles(type: extensions == null ? FileType.any : FileType.custom, allowedExtensions: extensions);
  if (files.isEmpty) return null;
  final f = files.first;
  return (f.name, await f.readAsBytes());
}

Future<List<(String, Uint8List)>> pickManyFiles({List<String>? extensions}) async {
  final files = await FilePicker.pickFiles(type: extensions == null ? FileType.any : FileType.custom, allowedExtensions: extensions);
  return [for (final f in files) (f.name, await f.readAsBytes())];
}

Future<String?> pickFilePath({List<String>? extensions}) async {
  final files = await FilePicker.pickFiles(type: extensions == null ? FileType.any : FileType.custom, allowedExtensions: extensions);
  if (files.isEmpty) return null;
  final f = files.first;
  if (f.path != null) return f.path;
  // Fournisseur de fichiers sans chemin direct (iOS) : copie temporaire.
  final dir = await getTemporaryDirectory();
  final out = File(p.join(dir.path, 'import', safeFileName(f.name)));
  await out.parent.create(recursive: true);
  await out.writeAsBytes(await f.readAsBytes());
  return out.path;
}

Future<String?> pickDirectory() => FilePicker.getDirectoryPath(dialogTitle: tr('Choisir un dossier', 'Choose a folder'));

const mimeTypes = {
  'pdf': 'application/pdf',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'csv': 'text/csv',
  'zip': 'application/zip',
  'json': 'application/json',
};

Future<Uint8List?> pickOneFileForImport() async => (await pickOneFile(extensions: const ['divisit', 'zip']))?.$2;

/// Archive ZIP en mémoire à partir de (nom, octets).
Uint8List zipFiles(List<(String, Uint8List)> files) {
  final arch = Archive();
  for (final (name, data) in files) {
    arch.addFile(ArchiveFile(name, data.length, data));
  }
  return Uint8List.fromList(ZipEncoder().encode(arch));
}
