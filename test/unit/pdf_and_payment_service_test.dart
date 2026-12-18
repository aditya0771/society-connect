import 'package:flutter_test/flutter_test.dart';
import 'package:society_connect/core/errors/app_exception.dart';
import 'package:society_connect/core/services/payment_service.dart';
import 'package:society_connect/core/services/pdf_receipt_service.dart';

void main() {
  group('PdfReceiptService', () {
    const pdf = PdfReceiptService();

    test('generates valid maintenance receipt PDF bytes', () async {
      final bytes = await pdf.buildMaintenanceReceiptPdf(
        MaintenanceReceiptPdfData(
          societyName: 'Sahyadri Heights CHS',
          societyAddress: 'Baner, Pune - 411045',
          registrationNumber: 'MH/PUN/HSG/2021/48921',
          receiptNumber: 'RCPT-20261218-001',
          memberName: 'Aarav Kulkarni',
          flatNumber: 'A-101',
          billingMonth: 'Dec 2026',
          paymentDate: DateTime.utc(2026, 12, 18, 10, 0),
          paymentAmount: 3500.00,
          paymentMethod: 'upi',
          transactionReference: 'UPI409123456',
          authorizedSignature: 'Treasurer',
        ),
      );
      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('generates separate rent receipt PDF bytes', () async {
      final bytes = await pdf.buildRentReceiptPdf(
        RentReceiptPdfData(
          landlordName: 'Rohan Deshmukh',
          tenantName: 'Sneha Joshi',
          propertyAddress: 'Sahyadri Heights CHS, Baner, Pune',
          flatNumber: 'A-102',
          rentPeriod: '01 Dec 2026 to 31 Dec 2026',
          rentAmount: 28000.00,
          paymentDate: DateTime.utc(2026, 12, 5),
          paymentMethod: 'net_banking',
          receiptNumber: 'RENT-20261205-001',
        ),
      );
      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });

  group('PaymentService safety checks', () {
    test('never simulates payment when gateway credentials are unconfigured', () async {
      const service = PaymentService();
      expect(service.isOnlineGatewayConfigured, isFalse);
      expect(
        () => service.createOnlineOrder(societyId: 'soc-1', billId: 'bill-1'),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'GATEWAY_NOT_CONFIGURED')),
      );
    });
  });
}
