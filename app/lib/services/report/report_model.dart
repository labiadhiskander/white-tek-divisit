import 'dart:typed_data';

/// Modèle documentaire indépendant du format de sortie (PDF, DOCX).
class ReportMeta {
  String title = '';
  String kindLabel = '';
  String docRef = '';
  String revision = 'V0.1';
  String date = '';
  String statusLabel = '';
  String confidentiality = 'Document confidentiel — diffusion restreinte';
  String companyName = 'WHITE-TEK Engineering & Consulting';
  String companyAddress = '';
  Uint8List? companyLogo;
  String clientName = '';
  Uint8List? clientLogo;
  String projectRef = '';
  String projectTitle = '';
  String siteAddress = '';
  String visitNumber = '';
  bool landscape = false;
  String lang = 'fr';
  bool demo = false;
  int primaryColor = 0xFF0B1F3A;
  int accentColor = 0xFF1A73E8;
}

class RevisionLine {
  final String index;
  final String date;
  final String author;
  final String description;
  const RevisionLine(this.index, this.date, this.author, this.description);
}

class ApprovalLine {
  final String role;
  final String name;
  final String date;
  final String comment;
  final Uint8List? signature;
  const ApprovalLine(this.role, this.name, this.date, this.comment, this.signature);
}

abstract class RBlock {}

class RParagraph extends RBlock {
  final String text;
  final bool italic;
  final bool bold;
  final bool note;
  RParagraph(this.text, {this.italic = false, this.bold = false, this.note = false});
}

class RBullets extends RBlock {
  final List<String> items;
  RBullets(this.items);
}

class RKeyValues extends RBlock {
  final List<(String, String)> rows;
  RKeyValues(this.rows);
}

class RCell {
  final String text;
  final int? color; // couleur de fond ARGB (statut / criticité)
  final bool bold;
  const RCell(this.text, {this.color, this.bold = false});
}

class RTable extends RBlock {
  final List<String> headers;
  final List<List<RCell>> rows;
  final List<double> widths; // proportions
  final String? caption;
  RTable(this.headers, this.rows, this.widths, {this.caption});
}

class RPhotoEntry {
  final String number;
  final Uint8List? image;
  final Uint8List? imageAfter;
  final String caption;
  final String room;
  final String lot;
  final String description;
  final String state;
  final int? stateColor;
  final String criticality;
  final int? criticalityColor;
  final String recommendation;
  final String action;
  RPhotoEntry({
    required this.number,
    required this.image,
    this.imageAfter,
    this.caption = '',
    this.room = '',
    this.lot = '',
    this.description = '',
    this.state = '',
    this.stateColor,
    this.criticality = '',
    this.criticalityColor,
    this.recommendation = '',
    this.action = '',
  });
}

class RPhotoTable extends RBlock {
  final String layout; // row | two | left | full | beforeafter
  final List<RPhotoEntry> entries;
  RPhotoTable(this.layout, this.entries);
}

class RImage extends RBlock {
  final Uint8List bytes;
  final String caption;
  RImage(this.bytes, this.caption);
}

class RPageBreak extends RBlock {}

class RSection {
  final String number;
  final String title;
  final int level; // 1 ou 2
  final List<RBlock> blocks;
  RSection(this.number, this.title, this.blocks, {this.level = 1});
}

class ReportModel {
  final ReportMeta meta;
  final List<RevisionLine> revisions;
  final List<ApprovalLine> approvals;
  final List<RSection> sections;
  final String disclaimer;
  final String signatureNotice;
  ReportModel({
    required this.meta,
    required this.revisions,
    required this.approvals,
    required this.sections,
    required this.disclaimer,
    required this.signatureNotice,
  });
}
