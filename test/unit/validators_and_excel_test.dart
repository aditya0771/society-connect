import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:society_connect/core/services/excel_service.dart';
import 'package:society_connect/core/utils/formatters.dart';

void main() {
  group('Validators & Formatters (India / INR / IST)', () {
    test('formats INR currency with rupee symbol', () {
      expect(Formatters.inr(2500), contains('₹'));
      expect(Formatters.inr(2500), contains('2,500.00'));
    });

    test('validates and normalizes Indian mobile numbers', () {
      expect(Validators.indianMobile('9876543210'), isNull);
      expect(Validators.indianMobile('+91 98765 43210'), isNull);
      expect(Validators.indianMobile('1234567890'), isNotNull);
      expect(Validators.normalizeIndianMobile('9876543210'), '+919876543210');
    });

    test('validates Indian pincodes and emails', () {
      expect(Validators.pincode('411045'), isNull);
      expect(Validators.pincode('011045'), isNotNull);
      expect(Validators.email('naik.aditya531@gmail.com'), isNull);
      expect(Validators.email('invalid-email'), isNotNull);
    });
  });

  group('ExcelService template generation, CSV parsing, and validation', () {
    const excel = ExcelService();

    test('builds non-empty XLSX templates for all 8 import types', () {
      for (final type in ExcelService.templateColumns.keys) {
        final bytes = excel.buildTemplateXlsx(type);
        expect(bytes, isNotEmpty, reason: 'Template for $type should not be empty');
      }
    });

    test('parses CSV and detects duplicates, invalid mobiles, and invalid emails', () {
      const csvData = 'full_name,phone,email,flat_number\n'
          'Aarav Kulkarni,9822011223,aarav@example.in,A-101\n'
          'Invalid Mobile,12345,bad@example.in,A-102\n'
          'Duplicate Mobile,9822011223,dup@example.in,A-103\n'
          'Bad Email,9822099887,not-an-email,A-104\n';

      final parsed = excel.parseBytes(
        bytes: Uint8List.fromList(utf8.encode(csvData)),
        extension: 'csv',
      );
      expect(parsed.rows.length, 4);

      final errors = excel.validateRows(
        entityType: 'owners',
        rows: parsed.rows,
        mapping: {
          'full_name': 'full_name',
          'phone': 'phone',
          'email': 'email',
        },
      );

      expect(errors.length, 3);
      expect(errors[0].rowNumber, 2);
      expect(errors[1].rowNumber, 3);
      expect(errors[2].rowNumber, 4);

      final failedCsv = excel.buildFailedRowsCsv(errors);
      expect(failedCsv, contains('Invalid Indian mobile number'));
    });
  });
}
