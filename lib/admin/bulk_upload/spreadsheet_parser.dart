import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:xml/xml.dart';

/// Parses a `.csv` or `.xlsx` file's bytes into a list of rows, each row a
/// map of lower-cased header name to cell value (as a string). Used by the
/// Bulk Upload screen so the rest of the pipeline doesn't care which file
/// format the admin picked.
List<Map<String, String>> parseSpreadsheetBytes(
  String fileName,
  Uint8List bytes,
) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.xlsx')) {
    return _parseXlsx(bytes);
  }
  return _parseCsv(bytes);
}

List<Map<String, String>> _parseCsv(Uint8List bytes) {
  final content = utf8.decode(bytes, allowMalformed: true);
  final rows = const CsvToListConverter(
    eol: '\n',
    shouldParseNumbers: false,
  ).convert(content.replaceAll('\r\n', '\n'));
  if (rows.isEmpty) return [];
  final headers = rows.first
      .map((h) => h.toString().trim().toLowerCase())
      .toList();
  return rows
      .skip(1)
      .where((r) => r.any((c) => c.toString().trim().isNotEmpty))
      .map((row) {
        final map = <String, String>{};
        for (var i = 0; i < headers.length && i < row.length; i++) {
          map[headers[i]] = row[i].toString();
        }
        return map;
      })
      .toList();
}

List<Map<String, String>> _parseXlsx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final sheetPath = _firstWorksheetPath(archive);
  final sheetFile = sheetPath == null ? null : archive.findFile(sheetPath);
  if (sheetFile == null) {
    throw const FormatException('XLSX workbook has no readable first sheet.');
  }
  final sharedFile = archive.findFile('xl/sharedStrings.xml');
  final sharedStrings = sharedFile == null
      ? const <String>[]
      : _xlsxElements(
              XmlDocument.parse(utf8.decode(sharedFile.content as List<int>)),
            )
            .where((element) => element.name.local == 'si')
            .map(_xlsxText)
            .toList();
  final sheet = XmlDocument.parse(utf8.decode(sheetFile.content as List<int>));
  final rows = <List<String>>[];
  for (final row in _xlsxElements(sheet)) {
    if (row.name.local != 'row') continue;
    final cells = <int, String>{};
    for (final cell in row.children.whereType<XmlElement>()) {
      if (cell.name.local != 'c') continue;
      final reference = _attributeValue(cell, 'r');
      final columnIndex = reference == null
          ? null
          : _xlsxColumnIndex(reference);
      if (columnIndex == null) continue;
      final cellType = _attributeValue(cell, 't');
      final valueElement = _firstChildElement(cell, 'v');
      var value = valueElement?.innerText ?? '';
      if (cellType == 's') {
        final index = int.tryParse(value);
        value = index != null && index >= 0 && index < sharedStrings.length
            ? sharedStrings[index]
            : '';
      } else if (cellType == 'inlineStr') {
        value = _xlsxText(cell);
      }
      cells[columnIndex] = value.trim();
    }
    if (cells.isNotEmpty) {
      final width =
          cells.keys.reduce((left, right) => left > right ? left : right) + 1;
      rows.add([
        for (var index = 0; index < width; index++) cells[index] ?? '',
      ]);
    }
  }
  if (rows.isEmpty) return [];
  final headers = rows.first
      .map((value) => value.trim().toLowerCase())
      .toList();
  return rows
      .skip(1)
      .where((row) => row.any((value) => value.trim().isNotEmpty))
      .map((row) {
        final map = <String, String>{};
        for (var i = 0; i < headers.length && i < row.length; i++) {
          map[headers[i]] = row[i];
        }
        return map;
      })
      .toList();
}

String? _firstWorksheetPath(Archive archive) {
  final workbook = archive.findFile('xl/workbook.xml');
  final relationships = archive.findFile('xl/_rels/workbook.xml.rels');
  if (workbook == null || relationships == null) {
    return archive.findFile('xl/worksheets/sheet1.xml') == null
        ? null
        : 'xl/worksheets/sheet1.xml';
  }
  final firstSheet = _firstElement(
    _xlsxElements(
      XmlDocument.parse(utf8.decode(workbook.content as List<int>)),
    ),
    'sheet',
  );
  final relationshipId = firstSheet == null
      ? null
      : _attributeValue(firstSheet, 'id');
  if (relationshipId == null) return null;
  XmlElement? relationship;
  for (final element in _xlsxElements(
    XmlDocument.parse(utf8.decode(relationships.content as List<int>)),
  )) {
    if (element.name.local == 'Relationship' &&
        _attributeValue(element, 'Id') == relationshipId) {
      relationship = element;
      break;
    }
  }
  final target = relationship == null
      ? null
      : _attributeValue(relationship, 'Target');
  if (target == null) return null;
  final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
  final parts = <String>[];
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(part);
    }
  }
  return parts.join('/');
}

Iterable<XmlElement> _xlsxElements(XmlNode node) sync* {
  for (final child in node.children) {
    if (child is XmlElement) {
      yield child;
      yield* _xlsxElements(child);
    }
  }
}

XmlElement? _firstElement(Iterable<XmlElement> elements, String localName) {
  for (final element in elements) {
    if (element.name.local == localName) return element;
  }
  return null;
}

XmlElement? _firstChildElement(XmlElement element, String localName) {
  for (final child in element.children.whereType<XmlElement>()) {
    if (child.name.local == localName) return child;
  }
  return null;
}

String _xlsxText(XmlElement element) {
  final text = StringBuffer();
  for (final child in _xlsxElements(element)) {
    if (child.name.local == 't') text.write(child.innerText);
  }
  return text.toString();
}

String? _attributeValue(XmlElement element, String localName) {
  for (final attribute in element.attributes) {
    if (attribute.name.local == localName) return attribute.value;
  }
  return null;
}

int? _xlsxColumnIndex(String cellReference) {
  final letters = RegExp(
    r'^[A-Z]+',
    caseSensitive: false,
  ).firstMatch(cellReference)?.group(0);
  if (letters == null) return null;
  var column = 0;
  for (final unit in letters.toUpperCase().codeUnits) {
    column = column * 26 + unit - 64;
  }
  return column - 1;
}
