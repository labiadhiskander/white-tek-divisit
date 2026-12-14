import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'ooxml_util.dart';

class SheetData {
  final String name;
  final List<String> headers;
  final List<List<Object?>> rows;
  final List<double> widths;
  SheetData(this.name, this.headers, this.rows, {List<double>? widths})
      : widths = widths ?? List.filled(headers.length, 18);
}

/// Classeur Excel (SpreadsheetML) : en-tête figé, filtre automatique,
/// nombres conservés en valeurs numériques.
class XlsxWriter {
  static Uint8List build(List<SheetData> sheets, {String headerColor = '0B1F3A'}) {
    final arch = Archive();
    void add(String n, String c) {
      final b = utf8.encode(c);
      arch.addFile(ArchiveFile(n, b.length, b));
    }

    add('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>');
    add('_rels/.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>');
    final names = <String>[];
    for (final s in sheets) {
      var n = s.name.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ');
      if (n.length > 31) n = n.substring(0, 31);
      while (names.contains(n)) {
        n = '${n.substring(0, n.length > 28 ? 28 : n.length)}_${names.length}';
      }
      names.add(n);
    }
    add('xl/workbook.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${xmlEsc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets><definedNames>'
        '${[for (var i = 0; i < sheets.length; i++) if (sheets[i].headers.isNotEmpty) '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">\'${xmlEsc(names[i])}\'!\$A\$1:\$${_col(sheets[i].headers.length - 1)}\$${sheets[i].rows.length + 1}</definedName>'].join()}'
        '</definedNames></workbook>');
    add('xl/_rels/workbook.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rIdS" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>');
    add('xl/styles.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2"><font><sz val="10"/><name val="Calibri"/></font><font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts>'
        '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF$headerColor"/><bgColor indexed="64"/></patternFill></fill></fills>'
        '<borders count="2"><border/><border><left style="thin"><color rgb="FFBDC1C6"/></left><right style="thin"><color rgb="FFBDC1C6"/></right><top style="thin"><color rgb="FFBDC1C6"/></top><bottom style="thin"><color rgb="FFBDC1C6"/></bottom></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf></cellXfs>'
        '</styleSheet>');
    for (var i = 0; i < sheets.length; i++) {
      add('xl/worksheets/sheet${i + 1}.xml', _sheet(sheets[i]));
    }
    return Uint8List.fromList(ZipEncoder().encode(arch));
  }

  static String _col(int i) {
    var s = '';
    var n = i;
    do {
      s = String.fromCharCode(65 + n % 26) + s;
      n = n ~/ 26 - 1;
    } while (n >= 0);
    return s;
  }

  static String _cell(String ref, Object? v, int style) {
    if (v == null) return '<c r="$ref" s="$style"/>';
    if (v is num && v.isFinite) return '<c r="$ref" s="$style"><v>$v</v></c>';
    return '<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">${xmlEsc(v.toString())}</t></is></c>';
  }

  static String _sheet(SheetData s) {
    final sb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>');
    for (var i = 0; i < s.widths.length; i++) {
      sb.write('<col min="${i + 1}" max="${i + 1}" width="${s.widths[i]}" customWidth="1"/>');
    }
    sb.write('</cols><sheetData><row r="1">');
    for (var i = 0; i < s.headers.length; i++) {
      sb.write(_cell('${_col(i)}1', s.headers[i], 1));
    }
    sb.write('</row>');
    for (var r = 0; r < s.rows.length; r++) {
      sb.write('<row r="${r + 2}">');
      for (var c = 0; c < s.rows[r].length; c++) {
        sb.write(_cell('${_col(c)}${r + 2}', s.rows[r][c], 2));
      }
      sb.write('</row>');
    }
    sb.write('</sheetData>');
    if (s.headers.isNotEmpty) sb.write('<autoFilter ref="A1:${_col(s.headers.length - 1)}${s.rows.length + 1}"/>');
    sb.write('<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/><pageSetup paperSize="9" orientation="landscape"/></worksheet>');
    return sb.toString();
  }
}

/// CSV (séparateur « ; », encodage UTF-8 avec BOM pour Excel FR).
class CsvWriter {
  static Uint8List build(List<String> headers, List<List<Object?>> rows) {
    String esc(Object? v) {
      final s = v?.toString() ?? '';
      if (s.contains(';') || s.contains('"') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
      return s;
    }

    final sb = StringBuffer('﻿');
    sb.writeln(headers.map(esc).join(';'));
    for (final r in rows) {
      sb.writeln(r.map(esc).join(';'));
    }
    return Uint8List.fromList(utf8.encode(sb.toString()));
  }
}
