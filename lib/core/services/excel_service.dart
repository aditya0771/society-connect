import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../utils/formatters.dart';

class ParsedImportSheet {
  const ParsedImportSheet({
    required this.headers,
    required this.rows,
  });

  final List<String> headers;
  final List<Map<String, dynamic>> rows;
}

class ImportValidationError {
  const ImportValidationError({
    required this.rowNumber,
    required this.fieldName,
    required this.message,
    required this.rawRow,
  });

  final int rowNumber;
  final String fieldName;
  final String message;
  final Map<String, dynamic> rawRow;
}

class ExcelService {
  const ExcelService();

  static const Map<String, List<String>> templateColumns = {
    'owners': ['full_name', 'phone', 'email', 'flat_number', 'building_code', 'ownership_percentage'],
    'tenants': ['full_name', 'phone', 'email', 'flat_number', 'lease_start_date', 'monthly_rent'],
    'secretaries': ['full_name', 'phone', 'email'],
    'treasurers': ['full_name', 'phone', 'email'],
    'security_guards': ['full_name', 'phone', 'email', 'employee_code', 'shift_name'],
    'flats': ['flat_number', 'building_code', 'wing_code', 'floor_number', 'bhk_type', 'carpet_area_sqft'],
    'parking': ['slot_number', 'vehicle_type', 'floor_or_zone', 'monthly_charge'],
    'maintenance': ['flat_number', 'billing_month', 'amount', 'due_date', 'notes'],
  };

  Uint8List buildTemplateXlsx(String entityType) {
    final cols = templateColumns[entityType] ?? ['full_name', 'phone', 'email'];
    final excel = Excel.createExcel();
    final sheet = excel[entityType];
    excel.delete('Sheet1');
    sheet.appendRow(cols.map((c) => TextCellValue(c)).toList());
    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? []);
  }

  ParsedImportSheet parseBytes({
    required Uint8List bytes,
    required String extension,
  }) {
    final ext = extension.toLowerCase();
    if (ext == 'csv') {
      final text = utf8.decode(bytes, allowMalformed: true).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      final table = const CsvToListConverter(eol: '\n', shouldParseNumbers: false).convert(text);
      if (table.isEmpty) return const ParsedImportSheet(headers: [], rows: []);
      final headers = table.first.map((e) => e.toString().trim()).toList();
      final rows = <Map<String, dynamic>>[];
      for (var i = 1; i < table.length; i++) {
        final rowList = table[i];
        if (rowList.every((c) => c.toString().trim().isEmpty)) continue;
        final map = <String, dynamic>{};
        for (var c = 0; c < headers.length; c++) {
          map[headers[c]] = c < rowList.length ? rowList[c].toString().trim() : '';
        }
        rows.add(map);
      }
      return ParsedImportSheet(headers: headers, rows: rows);
    }

    // XLSX / XLS parsing
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      return const ParsedImportSheet(headers: [], rows: []);
    }
    final sheet = excel.tables.values.first;
    if (sheet.rows.isEmpty) {
      return const ParsedImportSheet(headers: [], rows: []);
    }
    final headers = sheet.rows.first.map((cell) => (cell?.value?.toString() ?? '').trim()).toList();
    final rows = <Map<String, dynamic>>[];
    for (var r = 1; r < sheet.rows.length; r++) {
      final rowCells = sheet.rows[r];
      if (rowCells.every((c) => (c?.value?.toString() ?? '').trim().isEmpty)) continue;
      final map = <String, dynamic>{};
      for (var c = 0; c < headers.length; c++) {
        map[headers[c]] = c < rowCells.length ? (rowCells[c]?.value?.toString() ?? '').trim() : '';
      }
      rows.add(map);
    }
    return ParsedImportSheet(headers: headers, rows: rows);
  }

  /// Client-side pre-flight validation before calling the transactional Edge Function.
  List<ImportValidationError> validateRows({
    required String entityType,
    required List<Map<String, dynamic>> rows,
    required Map<String, String> mapping,
  }) {
    final errors = <ImportValidationError>[];
    final seen = <String>{};
    final seenPhones = <String>{};
    final seenEmails = <String>{};

    for (var i = 0; i < rows.length; i++) {
      final rowNum = i + 1;
      final raw = rows[i];
      String getVal(String field) {
        final col = mapping[field] ?? field;
        return (raw[col] ?? '').toString().trim();
      }

      if (entityType == 'flats') {
        final flatNo = getVal('flat_number');
        final bCode = getVal('building_code');
        if (flatNo.isEmpty) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'flat_number', message: 'Flat number is mandatory', rawRow: raw));
          continue;
        }
        final key = '${bCode.toUpperCase()}:${flatNo.toUpperCase()}';
        if (!seen.add(key)) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'flat_number', message: 'Duplicate flat $flatNo', rawRow: raw));
        }
      } else if (entityType == 'parking') {
        final slot = getVal('slot_number');
        if (slot.isEmpty) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'slot_number', message: 'Slot number is mandatory', rawRow: raw));
          continue;
        }
        if (!seen.add(slot.toUpperCase())) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'slot_number', message: 'Duplicate parking slot $slot', rawRow: raw));
        }
      } else if (entityType == 'maintenance') {
        final flatNo = getVal('flat_number');
        final amt = double.tryParse(getVal('amount'));
        if (flatNo.isEmpty || amt == null || amt <= 0) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'amount', message: 'Valid flat_number and positive amount required', rawRow: raw));
        }
      } else {
        final name = getVal('full_name');
        final phone = getVal('phone');
        final email = getVal('email');
        if (name.isEmpty) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'full_name', message: 'Full name is mandatory', rawRow: raw));
        }
        if (Validators.indianMobile(phone) != null) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'phone', message: 'Invalid Indian mobile number', rawRow: raw));
        }
        if (email.isNotEmpty && Validators.email(email) != null) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'email', message: 'Invalid email address', rawRow: raw));
        }
        final normPhone = Validators.normalizeIndianMobile(phone);
        if (normPhone != null && !seenPhones.add(normPhone)) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'phone', message: 'Duplicate mobile number in file', rawRow: raw));
        } else if (email.isNotEmpty && Validators.email(email) == null && !seenEmails.add(email.toLowerCase())) {
          errors.add(ImportValidationError(rowNumber: rowNum, fieldName: 'email', message: 'Duplicate email address in file', rawRow: raw));
        }
      }
    }
    return errors;
  }

  String buildFailedRowsCsv(List<ImportValidationError> errors) {
    final rows = <List<dynamic>>[
      ['Row Number', 'Field', 'Error Message', 'Raw Data'],
      ...errors.map((e) => [e.rowNumber, e.fieldName, e.message, jsonEncode(e.rawRow)]),
    ];
    return const ListToCsvConverter().convert(rows);
  }

  Uint8List buildReportExcel({
    required String sheetName,
    required List<String> headers,
    required List<List<dynamic>> rows,
  }) {
    final excel = Excel.createExcel();
    final sheet = excel[sheetName];
    excel.delete('Sheet1');
    sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());
    for (final row in rows) {
      sheet.appendRow(row.map((v) => TextCellValue(v?.toString() ?? '')).toList());
    }
    return Uint8List.fromList(excel.encode() ?? []);
  }

  Future<File> saveAndShareBytes(Uint8List bytes, String fileName) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: fileName);
    return file;
  }
}
