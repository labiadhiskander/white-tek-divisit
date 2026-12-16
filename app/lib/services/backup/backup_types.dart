// Types communs aux sauvegardes (sans dépendance au système de fichiers).

class BackupInfo {
  final String path;
  final int createdAt;
  final bool encrypted;
  final int entities;
  final int files;
  final int size;
  final String sha256;
  BackupInfo(this.path, this.createdAt, this.encrypted, this.entities, this.files, this.size, this.sha256);
  Map<String, dynamic> toJson() => {'path': path, 'createdAt': createdAt, 'encrypted': encrypted, 'entities': entities, 'files': files, 'size': size, 'sha256': sha256};
  static BackupInfo fromJson(Map<String, dynamic> m) =>
      BackupInfo(m['path'], m['createdAt'], m['encrypted'], m['entities'], m['files'], m['size'], m['sha256'] ?? '');
}

class VerifyResult {
  final bool ok;
  final int checked;
  final List<String> errors;
  final Map<String, dynamic> header;
  VerifyResult(this.ok, this.checked, this.errors, this.header);
}
