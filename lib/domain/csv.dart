/// A small CSV reader/writer (quoted fields, doubled quotes, CRLF or LF).
library;

List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var i = 0;
  // A leading byte-order mark from a spreadsheet export is not data.
  if (text.startsWith('﻿')) i = 1;
  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    if (row.any((f) => f.trim().isNotEmpty)) rows.add(row);
    row = <String>[];
  }

  for (; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"' && field.isEmpty) {
      quoted = true;
    } else if (c == ',' || c == '\t') {
      endField();
    } else if (c == '\n') {
      endRow();
    } else if (c != '\r') {
      field.write(c);
    }
  }
  endRow();
  return rows;
}

String csvField(String value) {
  // A leading = + - @ would run as a formula when the file is opened in a
  // spreadsheet; a leading apostrophe makes it plain text.
  var v = value;
  if (RegExp(r'^[=+\-@]').hasMatch(v)) v = "'$v";
  return RegExp(r'[",\r\n]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;
}

String csvLine(List<String> fields) => fields.map(csvField).join(',');
