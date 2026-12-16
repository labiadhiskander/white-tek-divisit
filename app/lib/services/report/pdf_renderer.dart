import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'report_model.dart';

class ReportFonts {
  final Uint8List regular;
  final Uint8List bold;
  final Uint8List italic;
  final Uint8List? symbols; // repli pour ≥ ≤ Ω etc.
  const ReportFonts(this.regular, this.bold, this.italic, [this.symbols]);
}

/// Rendu PDF vectoriel (texte sélectionnable, police embarquée, sommaire,
/// signets, en-têtes de tableaux répétés, lignes insécables).
class PdfRenderer {
  final ReportFonts fonts;
  PdfRenderer(this.fonts);

  late pw.Font _reg;
  late pw.Font _bold;
  late pw.Font _it;
  pw.Font? _sym;
  late PdfColor _primary;

  Future<Uint8List> render(ReportModel r) async {
    _reg = pw.Font.ttf(fonts.regular.buffer.asByteData());
    _bold = pw.Font.ttf(fonts.bold.buffer.asByteData());
    _it = pw.Font.ttf(fonts.italic.buffer.asByteData());
    _sym = fonts.symbols == null ? null : pw.Font.ttf(fonts.symbols!.buffer.asByteData());
    _primary = PdfColor.fromInt(r.meta.primaryColor);
    // Passe 1 : relevé des numéros de page des sections ; passe 2 : sommaire exact.
    final pages = <String, int>{};
    await _build(r, pages, record: true).save();
    final out = await _build(r, Map.of(pages), record: false).save();
    return out;
  }

  PdfPageFormat _format(ReportMeta m) =>
      (m.landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4).copyWith(
        marginLeft: 18 * PdfPageFormat.mm,
        marginRight: 18 * PdfPageFormat.mm,
        marginTop: 14 * PdfPageFormat.mm,
        marginBottom: 14 * PdfPageFormat.mm,
      );

  pw.TextStyle get _small => pw.TextStyle(font: _reg, fontSize: 7.5, color: PdfColors.grey700);

  pw.Document _build(ReportModel r, Map<String, int> pages, {required bool record}) {
    final m = r.meta;
    final doc = pw.Document(
      title: m.title,
      author: m.companyName,
      subject: '${m.projectRef} ${m.projectTitle}',
      creator: 'WHITE-TEK DiVisit 1.1.0',
      theme: pw.ThemeData.withFont(base: _reg, bold: _bold, italic: _it, boldItalic: _bold, fontFallback: [if (_sym != null) _sym!]).copyWith(
        defaultTextStyle: pw.TextStyle(font: _reg, fontSize: 9.5, lineSpacing: 1.5, fontFallback: [if (_sym != null) _sym!]),
      ),
    );
    final format = _format(m);

    // ----------------------------------------------------------- page de garde
    doc.addPage(pw.Page(
      pageFormat: format,
      build: (ctx) => _cover(r),
    ));

    // ----------------------------- fiche documentaire + sommaire (front matter)
    doc.addPage(pw.MultiPage(
      pageFormat: format,
      header: (ctx) => _header(m),
      footer: (ctx) => _footer(m, ctx),
      build: (ctx) => [
        _h1('Fiche documentaire'),
        _kv([
          ('Client', m.clientName),
          ('Projet', '${m.projectRef} — ${m.projectTitle}'),
          ('Adresse du site', m.siteAddress),
          ('Type de document', m.kindLabel),
          ('Référence documentaire', m.docRef),
          ('Indice de révision', m.revision),
          ('Date', m.date),
          ('Statut', m.statusLabel),
          ('Visite', m.visitNumber),
        ]),
        pw.SizedBox(height: 10),
        _h2('Historique des révisions'),
        _table(['Indice', 'Date', 'Auteur', 'Description'],
            r.revisions.map((e) => [RCell(e.index, bold: true), RCell(e.date), RCell(e.author), RCell(e.description)]).toList(), [1, 1.4, 2, 5]),
        pw.SizedBox(height: 10),
        _h2('Rédaction, vérification et approbation'),
        _approvals(r),
        pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(r.signatureNotice, style: _small)),
        pw.NewPage(),
        _h1('Sommaire'),
        ...r.sections.map((s) => pw.Padding(
              padding: pw.EdgeInsets.only(left: s.level == 1 ? 0 : 14, bottom: 3),
              child: pw.Row(children: [
                pw.Text('${s.number}. ${s.title}', style: pw.TextStyle(font: s.level == 1 ? _bold : _reg)),
                pw.SizedBox(width: 6),
                pw.Expanded(child: pw.Divider(borderStyle: pw.BorderStyle.dotted, thickness: 0.4)),
                pw.SizedBox(width: 6),
                pw.Text(pages['s${s.number}']?.toString() ?? ''),
              ]),
            )),
      ],
    ));

    // ------------------------------------------------------------------ corps
    doc.addPage(pw.MultiPage(
      pageFormat: format,
      header: (ctx) => _header(m),
      footer: (ctx) => _footer(m, ctx),
      build: (ctx) => [
        for (final s in r.sections) ...[
          pw.Builder(builder: (c) {
            if (record) pages['s${s.number}'] = c.pageNumber;
            return pw.Header(
              level: s.level,
              title: '${s.number}. ${s.title}',
              text: '${s.number}. ${s.title}',
              textStyle: pw.TextStyle(font: _bold, fontSize: s.level == 1 ? 14 : 11.5, color: _primary),
              decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _primary, width: s.level == 1 ? 1.2 : 0.5))),
              padding: const pw.EdgeInsets.only(bottom: 3),
              margin: const pw.EdgeInsets.only(top: 10, bottom: 6),
            );
          }),
          for (final b in s.blocks) ..._block(b, format),
        ],
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(color: PdfColors.grey100, border: pw.Border.all(color: PdfColors.grey400, width: 0.5)),
          child: pw.Text(r.disclaimer, style: pw.TextStyle(font: _it, fontSize: 8, color: PdfColors.grey800)),
        ),
      ],
    ));
    return doc;
  }

  // ------------------------------------------------------------------ widgets
  pw.Widget _cover(ReportModel r) {
    final m = r.meta;
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        m.companyLogo != null ? pw.Image(pw.MemoryImage(m.companyLogo!), height: 48) : pw.Text(m.companyName, style: pw.TextStyle(font: _bold, fontSize: 14, color: _primary)),
        if (m.clientLogo != null) pw.Image(pw.MemoryImage(m.clientLogo!), height: 48),
      ]),
      pw.Spacer(),
      if (m.demo)
        pw.Container(
          padding: const pw.EdgeInsets.all(6),
          margin: const pw.EdgeInsets.only(bottom: 12),
          color: PdfColors.orange100,
          child: pw.Text('DONNÉES FICTIVES — DOCUMENT DE DÉMONSTRATION', style: pw.TextStyle(font: _bold, color: PdfColors.orange900)),
        ),
      pw.Text(m.kindLabel.toUpperCase(), style: pw.TextStyle(font: _bold, fontSize: 11, color: PdfColors.grey700, letterSpacing: 1.2)),
      pw.SizedBox(height: 6),
      pw.Text(m.title, style: pw.TextStyle(font: _bold, fontSize: 24, color: _primary)),
      pw.SizedBox(height: 14),
      pw.Container(height: 3, width: 80, color: _primary),
      pw.SizedBox(height: 14),
      pw.Text('${m.projectRef} — ${m.projectTitle}', style: pw.TextStyle(font: _bold, fontSize: 13)),
      pw.SizedBox(height: 4),
      pw.Text(m.clientName, style: const pw.TextStyle(fontSize: 12)),
      if (m.siteAddress.isNotEmpty) pw.Text(m.siteAddress, style: pw.TextStyle(font: _reg, fontSize: 10, color: PdfColors.grey700)),
      pw.Spacer(),
      _kv([('Référence', m.docRef), ('Indice', m.revision), ('Date', m.date), ('Statut', m.statusLabel), ('Visite', m.visitNumber)]),
      pw.SizedBox(height: 18),
      pw.Text(m.companyName, style: pw.TextStyle(font: _bold, color: _primary)),
      if (m.companyAddress.isNotEmpty) pw.Text(m.companyAddress, style: _small),
      pw.SizedBox(height: 6),
      pw.Text(m.confidentiality, style: pw.TextStyle(font: _it, fontSize: 8, color: PdfColors.red800)),
    ]);
  }

  pw.Widget _header(ReportMeta m) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 8),
        padding: const pw.EdgeInsets.only(bottom: 4),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.5))),
        child: pw.Row(children: [
          if (m.companyLogo != null) pw.Padding(padding: const pw.EdgeInsets.only(right: 6), child: pw.Image(pw.MemoryImage(m.companyLogo!), height: 16)),
          pw.Expanded(child: pw.Text('${m.title} — ${m.projectRef}', style: _small, maxLines: 1)),
          pw.Text('${m.docRef}  ${m.revision}', style: _small),
        ]),
      );

  pw.Widget _footer(ReportMeta m, pw.Context ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 6),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text('${m.companyName} — ${m.confidentiality}${m.demo ? ' — DONNÉES FICTIVES' : ''}', style: _small, maxLines: 1)),
          pw.Text('Page ${ctx.pageNumber} / ${ctx.pagesCount}', style: _small),
        ]),
      );

  pw.Widget _h1(String t) => pw.Header(
        level: 1,
        text: t,
        textStyle: pw.TextStyle(font: _bold, fontSize: 14, color: _primary),
        decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _primary, width: 1.2))),
        padding: const pw.EdgeInsets.only(bottom: 3),
        margin: const pw.EdgeInsets.only(bottom: 6),
      );

  pw.Widget _h2(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Text(t, style: pw.TextStyle(font: _bold, fontSize: 11, color: _primary)),
      );

  pw.Widget _kv(List<(String, String)> rows) => pw.Table(
        columnWidths: const {0: pw.FlexColumnWidth(1.3), 1: pw.FlexColumnWidth(4)},
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
        children: [
          for (final r in rows.where((e) => e.$2.trim().isNotEmpty))
            pw.TableRow(children: [
              pw.Container(color: PdfColors.grey100, padding: const pw.EdgeInsets.all(4), child: pw.Text(r.$1, style: pw.TextStyle(font: _bold, fontSize: 9))),
              pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text(r.$2)),
            ]),
        ],
      );

  pw.Widget _approvals(ReportModel r) => pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.5),
        columnWidths: const {0: pw.FlexColumnWidth(1.4), 1: pw.FlexColumnWidth(2), 2: pw.FlexColumnWidth(1.3), 3: pw.FlexColumnWidth(2.5), 4: pw.FlexColumnWidth(2)},
        children: [
          pw.TableRow(
              repeat: true,
              decoration: pw.BoxDecoration(color: _primary),
              children: ['Étape', 'Nom', 'Date', 'Commentaire', 'Visa / signature'].map((h) => _hc(h)).toList()),
          for (final a in r.approvals)
            pw.TableRow(verticalAlignment: pw.TableCellVerticalAlignment.middle, children: [
              _c(RCell(a.role, bold: true)),
              _c(RCell(a.name)),
              _c(RCell(a.date)),
              _c(RCell(a.comment)),
              pw.Container(
                height: 42,
                padding: const pw.EdgeInsets.all(3),
                child: a.signature != null ? pw.Image(pw.MemoryImage(a.signature!), fit: pw.BoxFit.contain) : pw.SizedBox(),
              ),
            ]),
        ],
      );

  pw.Widget _hc(String h) => pw.Padding(
        padding: const pw.EdgeInsets.all(4),
        child: pw.Text(h, style: pw.TextStyle(font: _bold, fontSize: 8.5, color: PdfColors.white)),
      );

  pw.Widget _c(RCell c) {
    final bg = c.color == null ? null : _tint(c.color!);
    return pw.Container(
      color: bg,
      padding: const pw.EdgeInsets.all(4),
      child: pw.Text(c.text, style: pw.TextStyle(font: c.bold ? _bold : _reg, fontSize: 8.5, color: c.color == null ? null : _dark(c.color!))),
    );
  }

  PdfColor _tint(int argb) {
    final c = PdfColor.fromInt(argb);
    return PdfColor(1 - (1 - c.red) * 0.18, 1 - (1 - c.green) * 0.18, 1 - (1 - c.blue) * 0.18);
  }

  PdfColor _dark(int argb) {
    final c = PdfColor.fromInt(argb);
    return PdfColor(c.red * 0.6, c.green * 0.6, c.blue * 0.6);
  }

  pw.Widget _table(List<String> headers, List<List<RCell>> rows, List<double> widths) => pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
        columnWidths: {for (var i = 0; i < widths.length; i++) i: pw.FlexColumnWidth(widths[i])},
        children: [
          pw.TableRow(repeat: true, decoration: pw.BoxDecoration(color: _primary), children: headers.map(_hc).toList()),
          for (final row in rows) pw.TableRow(children: row.map(_c).toList()),
        ],
      );

  List<pw.Widget> _block(RBlock b, PdfPageFormat f) {
    if (b is RParagraph) {
      return [
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: pw.Text(b.text,
              textAlign: pw.TextAlign.justify,
              style: pw.TextStyle(
                font: b.bold ? _bold : (b.italic ? _it : _reg),
                fontSize: b.note ? 8.5 : (b.bold ? 10.5 : 9.5),
                color: b.note ? PdfColors.grey700 : (b.bold ? _primary : null),
              )),
        )
      ];
    }
    if (b is RBullets) {
      return b.items.map((t) => pw.Bullet(text: t, style: const pw.TextStyle(fontSize: 9.5))).toList();
    }
    if (b is RKeyValues) return [_kv(b.rows), pw.SizedBox(height: 6)];
    if (b is RTable) return [_table(b.headers, b.rows, b.widths), pw.SizedBox(height: 8)];
    if (b is RImage) {
      return [
        pw.Center(child: pw.Image(pw.MemoryImage(b.bytes), height: f.availableHeight * 0.6, fit: pw.BoxFit.contain)),
        pw.Center(child: pw.Text(b.caption, style: pw.TextStyle(font: _it, fontSize: 8.5))),
      ];
    }
    if (b is RPageBreak) return [pw.NewPage()];
    if (b is RPhotoTable) return _photos(b, f);
    return const [];
  }

  pw.Widget _photo(Uint8List? bytes, double height) => bytes == null
      ? pw.Container(height: height, alignment: pw.Alignment.center, color: PdfColors.grey200, child: pw.Text('Image indisponible', style: _small))
      : pw.Image(pw.MemoryImage(bytes), height: height, fit: pw.BoxFit.contain);

  pw.Widget _caption(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 2),
        child: pw.Text(t, style: pw.TextStyle(font: _it, fontSize: 8), textAlign: pw.TextAlign.center),
      );

  pw.Widget _details(RPhotoEntry e) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Constat ${e.number}', style: pw.TextStyle(font: _bold, fontSize: 9.5, color: _primary)),
        if (e.room.isNotEmpty || e.lot.isNotEmpty) pw.Text([e.room, e.lot].where((x) => x.isNotEmpty).join(' — '), style: _small),
        pw.SizedBox(height: 3),
        if (e.description.isNotEmpty) pw.Text(e.description, style: const pw.TextStyle(fontSize: 8.5)),
        pw.SizedBox(height: 3),
        pw.Wrap(spacing: 4, runSpacing: 2, children: [
          if (e.state.isNotEmpty) _chip(e.state, e.stateColor),
          if (e.criticality.isNotEmpty) _chip(e.criticality, e.criticalityColor),
        ]),
        if (e.recommendation.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: pw.Text('Recommandation : ${e.recommendation}', style: const pw.TextStyle(fontSize: 8.5))),
        if (e.action.isNotEmpty) pw.Text('Action attendue : ${e.action}', style: const pw.TextStyle(fontSize: 8.5)),
      ]);

  pw.Widget _chip(String t, int? color) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: pw.BoxDecoration(color: color == null ? PdfColors.grey200 : _tint(color), borderRadius: pw.BorderRadius.circular(3)),
        child: pw.Text(t, style: pw.TextStyle(font: _bold, fontSize: 7.5, color: color == null ? null : _dark(color))),
      );

  List<pw.Widget> _photos(RPhotoTable t, PdfPageFormat f) {
    final maxH = f.availableHeight;
    final border = pw.TableBorder.all(color: PdfColors.grey400, width: 0.4);
    switch (t.layout) {
      case 'row':
        return [
          pw.Table(border: border, columnWidths: const {
            0: pw.FlexColumnWidth(0.9), 1: pw.FlexColumnWidth(3.2), 2: pw.FlexColumnWidth(1.6), 3: pw.FlexColumnWidth(3), 4: pw.FlexColumnWidth(1.4), 5: pw.FlexColumnWidth(1.4), 6: pw.FlexColumnWidth(2.4),
          }, children: [
            pw.TableRow(repeat: true, decoration: pw.BoxDecoration(color: _primary), children: ['N°', 'Photographie', 'Local / lot', 'Description du constat', 'État', 'Criticité', 'Recommandation / action'].map(_hc).toList()),
            for (final e in t.entries)
              pw.TableRow(children: [
                _c(RCell(e.number, bold: true)),
                pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Column(children: [_photo(e.image, 95), _caption(e.caption)])),
                _c(RCell('${e.room}\n${e.lot}')),
                _c(RCell(e.description)),
                _c(RCell(e.state, color: e.stateColor)),
                _c(RCell(e.criticality, color: e.criticalityColor)),
                _c(RCell([e.recommendation, e.action].where((x) => x.isNotEmpty).join('\n'))),
              ]),
          ]),
        ];
      case 'two':
        final rows = <pw.TableRow>[];
        for (var i = 0; i < t.entries.length; i += 2) {
          final pair = t.entries.sublist(i, i + 2 > t.entries.length ? t.entries.length : i + 2);
          rows.add(pw.TableRow(children: [
            for (final e in pair)
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [_photo(e.image, 150), _caption(e.caption), pw.SizedBox(height: 3), _details(e)]),
              ),
            if (pair.length == 1) pw.SizedBox(),
          ]));
        }
        return [pw.Table(border: border, children: rows)];
      case 'full':
        return [
          for (final e in t.entries)
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.all(4),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 0.4)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                _photo(e.image, maxH * 0.55),
                _caption(e.caption),
                pw.SizedBox(height: 4),
                _details(e),
              ]),
            ),
        ];
      case 'beforeafter':
        return [
          pw.Table(border: border, columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(1)}, children: [
            pw.TableRow(repeat: true, decoration: pw.BoxDecoration(color: _primary), children: [_hc('Avant correction'), _hc('Après correction')]),
            for (final e in t.entries) ...[
              pw.TableRow(children: [
                pw.Padding(padding: const pw.EdgeInsets.all(4), child: _photo(e.image, 140)),
                pw.Padding(padding: const pw.EdgeInsets.all(4), child: _photo(e.imageAfter, 140)),
              ]),
              pw.TableRow(children: [
                pw.Padding(padding: const pw.EdgeInsets.all(4), child: _details(e)),
                pw.Padding(padding: const pw.EdgeInsets.all(4), child: _caption(e.caption)),
              ]),
            ],
          ]),
        ];
      case 'left':
      default:
        return [
          pw.Table(border: border, columnWidths: const {0: pw.FlexColumnWidth(1.1), 1: pw.FlexColumnWidth(1)}, children: [
            pw.TableRow(repeat: true, decoration: pw.BoxDecoration(color: _primary), children: [_hc('Photographie'), _hc('Constat')]),
            for (final e in t.entries)
              pw.TableRow(children: [
                pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Column(children: [_photo(e.image, 175), _caption(e.caption)])),
                pw.Padding(padding: const pw.EdgeInsets.all(5), child: _details(e)),
              ]),
          ]),
        ];
    }
  }
}
