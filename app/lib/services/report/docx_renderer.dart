import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'ooxml_util.dart';
import 'report_model.dart';

/// Générateur Word (OOXML) : document entièrement modifiable, styles de titres
/// natifs, sommaire Word (champ TOC), tableaux à en-tête répété et lignes
/// insécables, images intégrées, en-tête / pied de page avec pagination.
class DocxRenderer {
  final _images = <(String, Uint8List)>[];
  late ReportMeta _m;
  late int _contentWidth; // twips
  int _docPrId = 1;

  Uint8List render(ReportModel r) {
    _m = r.meta;
    _images.clear();
    _docPrId = 1;
    final pageW = _m.landscape ? 16838 : 11906;
    final pageH = _m.landscape ? 11906 : 16838;
    const margin = 1020;
    _contentWidth = pageW - 2 * margin;

    final body = StringBuffer();
    _cover(body, r);
    body.write(_pageBreak());
    _fiche(body, r);
    body.write(_pageBreak());
    body.write(_p('Sommaire', style: 'TOCHeading'));
    body.write(_toc());
    body.write(_pageBreak());
    for (final s in r.sections) {
      body.write(_p('${s.number}. ${s.title}', style: s.level == 1 ? 'Heading1' : 'Heading2'));
      for (final b in s.blocks) {
        _block(body, b);
      }
    }
    body.write(_p(r.disclaimer, style: 'Note'));

    final sect = '<w:sectPr><w:headerReference w:type="default" r:id="rIdHeader1"/><w:footerReference w:type="default" r:id="rIdFooter1"/>'
        '<w:pgSz w:w="$pageW" w:h="$pageH"${_m.landscape ? ' w:orient="landscape"' : ''}/>'
        '<w:pgMar w:top="1134" w:right="$margin" w:bottom="1134" w:left="$margin" w:header="567" w:footer="567" w:gutter="0"/>'
        '<w:titlePg/></w:sectPr>';

    final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document $_ns><w:body>$body$sect</w:body></w:document>';

    final arch = Archive();
    void add(String name, String content) {
      final bytes = utf8.encode(content);
      arch.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('[Content_Types].xml', _contentTypes());
    add('_rels/.rels', _rootRels);
    add('docProps/core.xml', _core(r));
    add('docProps/app.xml', _app);
    add('word/document.xml', document);
    add('word/styles.xml', _styles(r.meta.primaryColor));
    add('word/settings.xml', _settings);
    add('word/header1.xml', _headerXml());
    add('word/footer1.xml', _footerXml());
    add('word/_rels/document.xml.rels', _docRels());
    for (final (name, bytes) in _images) {
      arch.addFile(ArchiveFile('word/media/$name', bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(arch));
  }

  static const _ns =
      'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';

  // ------------------------------------------------------------- paragraphes
  String _runs(String text, {bool bold = false, bool italic = false, int? size, String? color}) {
    final rpr = StringBuffer();
    if (bold) rpr.write('<w:b/>');
    if (italic) rpr.write('<w:i/>');
    if (color != null) rpr.write('<w:color w:val="$color"/>');
    if (size != null) rpr.write('<w:sz w:val="$size"/><w:szCs w:val="$size"/>');
    final pr = rpr.isEmpty ? '' : '<w:rPr>$rpr</w:rPr>';
    final lines = text.split('\n');
    final sb = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) sb.write('<w:r>$pr<w:br/></w:r>');
      sb.write('<w:r>$pr<w:t xml:space="preserve">${xmlEsc(lines[i])}</w:t></w:r>');
    }
    return sb.toString();
  }

  String _p(String text, {String? style, bool bold = false, bool italic = false, int? size, String? color, String? align, bool keepNext = false}) {
    final ppr = StringBuffer();
    if (style != null) ppr.write('<w:pStyle w:val="$style"/>');
    if (keepNext) ppr.write('<w:keepNext/>');
    if (align != null) ppr.write('<w:jc w:val="$align"/>');
    return '<w:p>${ppr.isEmpty ? '' : '<w:pPr>$ppr</w:pPr>'}${_runs(text, bold: bold, italic: italic, size: size, color: color)}</w:p>';
  }

  String _pageBreak() => '<w:p><w:r><w:br w:type="page"/></w:r></w:p>';

  String _toc() => '<w:p><w:r><w:fldChar w:fldCharType="begin" w:dirty="true"/></w:r>'
      '<w:r><w:instrText xml:space="preserve"> TOC \\o "1-2" \\h \\z \\u </w:instrText></w:r>'
      '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
      '<w:r><w:t>Sommaire : clic droit puis « Mettre à jour les champs » (F9) si Word ne l\'a pas actualisé à l\'ouverture.</w:t></w:r>'
      '<w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>';

  // ------------------------------------------------------------------ images
  String _image(Uint8List bytes, double maxWidthTw, double maxHeightTw, {String align = 'center'}) {
    final size = imageSize(bytes) ?? (800, 600);
    final ext = isPng(bytes) ? 'png' : 'jpeg';
    final name = 'image${_images.length + 1}.$ext';
    _images.add((name, bytes));
    final rid = 'rIdImg${_images.length}';
    var w = maxWidthTw;
    var h = w * size.$2 / size.$1;
    if (h > maxHeightTw) {
      h = maxHeightTw;
      w = h * size.$1 / size.$2;
    }
    final cx = (w * 635).round(); // 1 twip = 635 EMU
    final cy = (h * 635).round();
    final id = _docPrId++;
    return '<w:p><w:pPr><w:jc w:val="$align"/><w:keepNext/></w:pPr><w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$id" name="Image $id"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic>'
        '<pic:nvPicPr><pic:cNvPr id="$id" name="$name"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$rid"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
        '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
  }

  // ----------------------------------------------------------------- tableaux
  String _cell(String content, int widthTw, {String? fill}) =>
      '<w:tc><w:tcPr><w:tcW w:w="$widthTw" w:type="dxa"/>${fill == null ? '' : '<w:shd w:val="clear" w:color="auto" w:fill="$fill"/>'}</w:tcPr>$content</w:tc>';

  String _cellText(RCell c, int w) {
    final fill = c.color == null ? null : tintHex(c.color!);
    final color = c.color == null ? null : darkHex(c.color!);
    return _cell(_p(c.text, style: 'TableText', bold: c.bold, color: color), w, fill: fill);
  }

  List<int> _widths(List<double> props) {
    final total = props.fold<double>(0, (a, b) => a + b);
    return props.map((p) => (_contentWidth * p / total).floor()).toList();
  }

  String _tableXml(List<String> headers, List<List<String>> rowsXml, List<int> widths, {bool header = true}) {
    final sb = StringBuffer('<w:tbl><w:tblPr><w:tblStyle w:val="DiVisitTable"/><w:tblW w:w="$_contentWidth" w:type="dxa"/>'
        '<w:tblBorders><w:top w:val="single" w:sz="4" w:color="A0A0A0"/><w:left w:val="single" w:sz="4" w:color="A0A0A0"/>'
        '<w:bottom w:val="single" w:sz="4" w:color="A0A0A0"/><w:right w:val="single" w:sz="4" w:color="A0A0A0"/>'
        '<w:insideH w:val="single" w:sz="4" w:color="A0A0A0"/><w:insideV w:val="single" w:sz="4" w:color="A0A0A0"/></w:tblBorders>'
        '<w:tblLayout w:type="fixed"/><w:tblCellMar><w:left w:w="70" w:type="dxa"/><w:right w:w="70" w:type="dxa"/></w:tblCellMar></w:tblPr><w:tblGrid>');
    for (final w in widths) {
      sb.write('<w:gridCol w:w="$w"/>');
    }
    sb.write('</w:tblGrid>');
    if (header && headers.isNotEmpty) {
      sb.write('<w:tr><w:trPr><w:tblHeader/><w:cantSplit/></w:trPr>');
      for (var i = 0; i < headers.length; i++) {
        sb.write(_cell(_p(headers[i], style: 'TableHeader'), widths[i], fill: hex6(_m.primaryColor)));
      }
      sb.write('</w:tr>');
    }
    for (final r in rowsXml) {
      sb.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>');
      sb.writeAll(r);
      sb.write('</w:tr>');
    }
    sb.write('</w:tbl>');
    sb.write(_p('', style: 'Spacer'));
    return sb.toString();
  }

  String _table(RTable t) {
    final w = _widths(t.widths);
    return _tableXml(t.headers, [for (final row in t.rows) [for (var i = 0; i < row.length; i++) _cellText(row[i], w[i])]], w);
  }

  String _kv(List<(String, String)> rows) {
    final w = _widths([1.3, 4]);
    return _tableXml(const [], [
      for (final r in rows.where((e) => e.$2.trim().isNotEmpty))
        [_cell(_p(r.$1, style: 'TableText', bold: true), w[0], fill: 'F1F3F4'), _cell(_p(r.$2, style: 'TableText'), w[1])]
    ], w, header: false);
  }

  // ----------------------------------------------------------------- contenu
  void _cover(StringBuffer b, ReportModel r) {
    if (_m.companyLogo != null) {
      b.write(_image(_m.companyLogo!, 3000, 900, align: 'left'));
    } else {
      b.write(_p(_m.companyName, bold: true, size: 28, color: hex6(_m.primaryColor)));
    }
    for (var i = 0; i < 6; i++) {
      b.write(_p(''));
    }
    if (_m.demo) b.write(_p('DONNÉES FICTIVES — DOCUMENT DE DÉMONSTRATION', bold: true, color: 'B45309'));
    b.write(_p(_m.kindLabel.toUpperCase(), bold: true, size: 22, color: '5F6368'));
    b.write(_p(_m.title, style: 'Title'));
    b.write(_p('${_m.projectRef} — ${_m.projectTitle}', bold: true, size: 26));
    b.write(_p(_m.clientName, size: 24));
    if (_m.siteAddress.isNotEmpty) b.write(_p(_m.siteAddress, color: '5F6368'));
    if (_m.clientLogo != null) b.write(_image(_m.clientLogo!, 2500, 900, align: 'left'));
    for (var i = 0; i < 4; i++) {
      b.write(_p(''));
    }
    b.write(_kv([('Référence', _m.docRef), ('Indice', _m.revision), ('Date', _m.date), ('Statut', _m.statusLabel), ('Visite', _m.visitNumber)]));
    b.write(_p(_m.companyName, bold: true, color: hex6(_m.primaryColor)));
    if (_m.companyAddress.isNotEmpty) b.write(_p(_m.companyAddress, size: 16));
    b.write(_p(_m.confidentiality, italic: true, size: 16, color: 'B91C1C'));
  }

  void _fiche(StringBuffer b, ReportModel r) {
    b.write(_p('Fiche documentaire', style: 'TOCHeading'));
    b.write(_kv([
      ('Client', _m.clientName),
      ('Projet', '${_m.projectRef} — ${_m.projectTitle}'),
      ('Adresse du site', _m.siteAddress),
      ('Type de document', _m.kindLabel),
      ('Référence documentaire', _m.docRef),
      ('Indice de révision', _m.revision),
      ('Date', _m.date),
      ('Statut', _m.statusLabel),
    ]));
    b.write(_p('Historique des révisions', style: 'Subtitle'));
    b.write(_table(RTable(['Indice', 'Date', 'Auteur', 'Description'], [
      for (final e in r.revisions) [RCell(e.index, bold: true), RCell(e.date), RCell(e.author), RCell(e.description)]
    ], [1, 1.4, 2, 5])));
    b.write(_p('Rédaction, vérification et approbation', style: 'Subtitle'));
    final w = _widths([1.4, 2, 1.3, 2.5, 2]);
    b.write(_tableXml(['Étape', 'Nom', 'Date', 'Commentaire', 'Visa / signature'], [
      for (final a in r.approvals)
        [
          _cellText(RCell(a.role, bold: true), w[0]),
          _cellText(RCell(a.name), w[1]),
          _cellText(RCell(a.date), w[2]),
          _cellText(RCell(a.comment), w[3]),
          _cell(a.signature == null ? _p('') : _image(a.signature!, w[4] - 200.0, 800), w[4]),
        ]
    ], w));
    b.write(_p(r.signatureNotice, style: 'Note'));
  }

  void _block(StringBuffer b, RBlock blk) {
    if (blk is RParagraph) {
      b.write(_p(blk.text, style: blk.note ? 'Note' : null, bold: blk.bold, italic: blk.italic, color: blk.bold ? hex6(_m.primaryColor) : null, keepNext: blk.bold));
    } else if (blk is RBullets) {
      for (final i in blk.items) {
        b.write(_p('•\t$i', style: 'ListBullet'));
      }
    } else if (blk is RKeyValues) {
      b.write(_kv(blk.rows));
    } else if (blk is RTable) {
      b.write(_table(blk));
    } else if (blk is RImage) {
      b.write(_image(blk.bytes, _contentWidth.toDouble(), 8000));
      b.write(_p(blk.caption, style: 'Caption'));
    } else if (blk is RPageBreak) {
      b.write(_pageBreak());
    } else if (blk is RPhotoTable) {
      _photos(b, blk);
    }
  }

  String _details(RPhotoEntry e) {
    final sb = StringBuffer();
    sb.write(_p('Constat ${e.number}', style: 'TableText', bold: true, color: hex6(_m.primaryColor)));
    if (e.room.isNotEmpty || e.lot.isNotEmpty) sb.write(_p([e.room, e.lot].where((x) => x.isNotEmpty).join(' — '), style: 'TableText', color: '5F6368'));
    if (e.description.isNotEmpty) sb.write(_p(e.description, style: 'TableText'));
    if (e.state.isNotEmpty) sb.write(_p('État : ${e.state}', style: 'TableText', bold: true, color: e.stateColor == null ? null : darkHex(e.stateColor!)));
    if (e.criticality.isNotEmpty) sb.write(_p('Criticité : ${e.criticality}', style: 'TableText', bold: true, color: e.criticalityColor == null ? null : darkHex(e.criticalityColor!)));
    if (e.recommendation.isNotEmpty) sb.write(_p('Recommandation : ${e.recommendation}', style: 'TableText'));
    if (e.action.isNotEmpty) sb.write(_p('Action attendue : ${e.action}', style: 'TableText'));
    return sb.toString();
  }

  String _photoCell(Uint8List? img, String caption, int w, double maxH) =>
      (img == null ? _p('Image indisponible', style: 'Caption') : _image(img, w - 200.0, maxH)) + _p(caption, style: 'Caption');

  void _photos(StringBuffer b, RPhotoTable t) {
    switch (t.layout) {
      case 'row':
        final w = _widths([0.9, 3.2, 1.6, 3, 1.4, 1.4, 2.4]);
        b.write(_tableXml(['N°', 'Photographie', 'Local / lot', 'Description du constat', 'État', 'Criticité', 'Recommandation / action'], [
          for (final e in t.entries)
            [
              _cellText(RCell(e.number, bold: true), w[0]),
              _cell(_photoCell(e.image, e.caption, w[1], 2200), w[1]),
              _cellText(RCell('${e.room}\n${e.lot}'), w[2]),
              _cellText(RCell(e.description), w[3]),
              _cellText(RCell(e.state, color: e.stateColor), w[4]),
              _cellText(RCell(e.criticality, color: e.criticalityColor), w[5]),
              _cellText(RCell([e.recommendation, e.action].where((x) => x.isNotEmpty).join('\n')), w[6]),
            ]
        ], w));
        break;
      case 'two':
        final w = _widths([1, 1]);
        final rows = <List<String>>[];
        for (var i = 0; i < t.entries.length; i += 2) {
          final pair = t.entries.sublist(i, i + 2 > t.entries.length ? t.entries.length : i + 2);
          rows.add([
            for (final e in pair) _cell(_photoCell(e.image, e.caption, w[0], 3400) + _details(e), w[0]),
            if (pair.length == 1) _cell(_p(''), w[1]),
          ]);
        }
        b.write(_tableXml(const [], rows, w, header: false));
        break;
      case 'full':
        for (final e in t.entries) {
          final w = _widths([1]);
          b.write(_tableXml(const [], [
            [_cell(_photoCell(e.image, e.caption, w[0], 7000) + _details(e), w[0])]
          ], w, header: false));
        }
        break;
      case 'beforeafter':
        final w = _widths([1, 1]);
        b.write(_tableXml(['Avant correction', 'Après correction'], [
          for (final e in t.entries) ...[
            [_cell(_photoCell(e.image, 'Avant — ${e.number}', w[0], 3200), w[0]), _cell(_photoCell(e.imageAfter, 'Après — ${e.number}', w[1], 3200), w[1])],
            [_cell(_details(e), w[0]), _cell(_p(e.caption, style: 'Caption'), w[1])],
          ]
        ], w));
        break;
      case 'left':
      default:
        final w = _widths([1.1, 1]);
        b.write(_tableXml(['Photographie', 'Constat'], [
          for (final e in t.entries) [_cell(_photoCell(e.image, e.caption, w[0], 4000), w[0]), _cell(_details(e), w[1])]
        ], w));
    }
  }

  // ------------------------------------------------------------ parties fixes
  String _contentTypes() => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="jpeg" ContentType="image/jpeg"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
      '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
      '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
      '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
      '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
      '</Types>';

  static const _rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
      '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
      '</Relationships>';

  String _docRels() {
    final sb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '<Relationship Id="rIdSettings" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>'
        '<Relationship Id="rIdHeader1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>'
        '<Relationship Id="rIdFooter1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>');
    for (var i = 0; i < _images.length; i++) {
      sb.write('<Relationship Id="rIdImg${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/${_images[i].$1}"/>');
    }
    sb.write('</Relationships>');
    return sb.toString();
  }

  String _core(ReportModel r) => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
      '<dc:title>${xmlEsc(r.meta.title)}</dc:title><dc:subject>${xmlEsc('${r.meta.projectRef} ${r.meta.projectTitle}')}</dc:subject>'
      '<dc:creator>${xmlEsc(r.meta.companyName)}</dc:creator><cp:revision>1</cp:revision>'
      '<dcterms:created xsi:type="dcterms:W3CDTF">${DateTime.now().toUtc().toIso8601String().split('.').first}Z</dcterms:created>'
      '</cp:coreProperties>';

  static const _app = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>WHITE-TEK DiVisit 1.0.0</Application></Properties>';

  static const _settings = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:updateFields w:val="true"/>'
      '<w:defaultTabStop w:val="360"/><w:characterSpacingControl w:val="doNotCompress"/><w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>';

  String _headerXml() => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:hdr $_ns>'
      '<w:p><w:pPr><w:pStyle w:val="Header"/><w:tabs><w:tab w:val="right" w:pos="$_contentWidth"/></w:tabs></w:pPr>'
      '${_runs('${_m.title} — ${_m.projectRef}', size: 15, color: '5F6368')}<w:r><w:tab/></w:r>${_runs('${_m.docRef}  ${_m.revision}', size: 15, color: '5F6368')}</w:p></w:hdr>';

  String _footerXml() => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:ftr $_ns>'
      '<w:p><w:pPr><w:pStyle w:val="Footer"/><w:tabs><w:tab w:val="right" w:pos="$_contentWidth"/></w:tabs></w:pPr>'
      '${_runs('${_m.companyName} — ${_m.confidentiality}${_m.demo ? ' — DONNÉES FICTIVES' : ''}', size: 14, color: '5F6368')}<w:r><w:tab/></w:r>'
      '${_runs('Page ', size: 14, color: '5F6368')}'
      '<w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:t>1</w:t></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:fldChar w:fldCharType="end"/></w:r>'
      '${_runs(' / ', size: 14, color: '5F6368')}'
      '<w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:instrText xml:space="preserve"> NUMPAGES </w:instrText></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:t>1</w:t></w:r><w:r><w:rPr><w:sz w:val="14"/></w:rPr><w:fldChar w:fldCharType="end"/></w:r>'
      '</w:p></w:ftr>';

  String _styles(int primary) {
    final c = hex6(primary);
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/><w:sz w:val="20"/><w:szCs w:val="20"/><w:lang w:val="fr-FR"/></w:rPr></w:rPrDefault>'
        '<w:pPrDefault><w:pPr><w:spacing w:after="100" w:line="264" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
        '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w:qFormat/><w:pPr><w:spacing w:after="240"/></w:pPr><w:rPr><w:b/><w:color w:val="$c"/><w:sz w:val="52"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Subtitle"><w:name w:val="Subtitle"/><w:basedOn w:val="Normal"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before="200" w:after="80"/></w:pPr><w:rPr><w:b/><w:color w:val="$c"/><w:sz w:val="22"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before="320" w:after="120"/><w:pBdr><w:bottom w:val="single" w:sz="8" w:space="2" w:color="$c"/></w:pBdr><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/><w:color w:val="$c"/><w:sz w:val="28"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before="200" w:after="80"/><w:outlineLvl w:val="1"/></w:pPr><w:rPr><w:b/><w:color w:val="$c"/><w:sz w:val="23"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="TOCHeading"><w:name w:val="TOC Heading"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:after="160"/></w:pPr><w:rPr><w:b/><w:color w:val="$c"/><w:sz w:val="28"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="TOC1"><w:name w:val="toc 1"/><w:basedOn w:val="Normal"/><w:pPr><w:tabs><w:tab w:val="right" w:leader="dot" w:pos="$_contentWidth"/></w:tabs><w:spacing w:after="60"/></w:pPr><w:rPr><w:b/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="TOC2"><w:name w:val="toc 2"/><w:basedOn w:val="Normal"/><w:pPr><w:tabs><w:tab w:val="right" w:leader="dot" w:pos="$_contentWidth"/></w:tabs><w:ind w:left="240"/><w:spacing w:after="40"/></w:pPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="TableText"><w:name w:val="DiVisit Table Text"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:before="20" w:after="20" w:line="240" w:lineRule="auto"/></w:pPr><w:rPr><w:sz w:val="17"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="TableHeader"><w:name w:val="DiVisit Table Header"/><w:basedOn w:val="TableText"/><w:rPr><w:b/><w:color w:val="FFFFFF"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Caption"><w:name w:val="caption"/><w:basedOn w:val="Normal"/><w:qFormat/><w:pPr><w:jc w:val="center"/><w:spacing w:after="60"/></w:pPr><w:rPr><w:i/><w:sz w:val="16"/><w:color w:val="3C4043"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Note"><w:name w:val="DiVisit Note"/><w:basedOn w:val="Normal"/><w:rPr><w:i/><w:sz w:val="16"/><w:color w:val="5F6368"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="ListBullet"><w:name w:val="List Bullet"/><w:basedOn w:val="Normal"/><w:pPr><w:tabs><w:tab w:val="left" w:pos="360"/></w:tabs><w:ind w:left="360" w:hanging="360"/><w:spacing w:after="40"/></w:pPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Spacer"><w:name w:val="DiVisit Spacer"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:after="0" w:line="120" w:lineRule="exact"/></w:pPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Header"><w:name w:val="header"/><w:basedOn w:val="Normal"/><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="4" w:space="1" w:color="BDC1C6"/></w:pBdr></w:pPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Footer"><w:name w:val="footer"/><w:basedOn w:val="Normal"/></w:style>'
        '<w:style w:type="table" w:styleId="DiVisitTable"><w:name w:val="DiVisit Table"/><w:tblPr><w:tblCellMar><w:top w:w="40" w:type="dxa"/><w:bottom w:w="40" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>'
        '</w:styles>';
  }
}
