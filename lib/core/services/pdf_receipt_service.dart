import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../utils/formatters.dart';

class MaintenanceReceiptPdfData {
  const MaintenanceReceiptPdfData({
    required this.societyName,
    required this.societyAddress,
    required this.registrationNumber,
    required this.receiptNumber,
    required this.memberName,
    required this.flatNumber,
    required this.billingMonth,
    required this.paymentDate,
    required this.paymentAmount,
    required this.paymentMethod,
    required this.transactionReference,
    required this.authorizedSignature,
  });

  final String societyName;
  final String societyAddress;
  final String registrationNumber;
  final String receiptNumber;
  final String memberName;
  final String flatNumber;
  final String billingMonth;
  final DateTime paymentDate;
  final double paymentAmount;
  final String paymentMethod;
  final String transactionReference;
  final String authorizedSignature;
}

class RentReceiptPdfData {
  const RentReceiptPdfData({
    required this.landlordName,
    required this.tenantName,
    required this.propertyAddress,
    required this.flatNumber,
    required this.rentPeriod,
    required this.rentAmount,
    required this.paymentDate,
    required this.paymentMethod,
    required this.receiptNumber,
  });

  final String landlordName;
  final String tenantName;
  final String propertyAddress;
  final String flatNumber;
  final String rentPeriod;
  final double rentAmount;
  final DateTime paymentDate;
  final String paymentMethod;
  final String receiptNumber;
}

class PdfReceiptService {
  const PdfReceiptService();

  Future<Uint8List> buildMaintenanceReceiptPdf(MaintenanceReceiptPdfData d) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: PdfColors.teal700,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          d.societyName,
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          d.societyAddress,
                          style: const pw.TextStyle(color: PdfColors.white, fontSize: 10),
                        ),
                        pw.Text(
                          'Reg. No: ${d.registrationNumber}',
                          style: const pw.TextStyle(color: PdfColors.white, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      'MAINTENANCE RECEIPT',
                      style: pw.TextStyle(
                        color: PdfColors.teal800,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            _keyValueTable([
              ['Receipt Number', d.receiptNumber],
              ['Member Name', d.memberName],
              ['Flat Number', d.flatNumber],
              ['Billing Month', d.billingMonth],
              ['Payment Date', Formatters.dateTimeIst(d.paymentDate)],
              ['Payment Method', d.paymentMethod.toUpperCase()],
              ['Transaction Reference', d.transactionReference],
              ['Amount Paid (INR)', 'Rs. ${d.paymentAmount.toStringAsFixed(2)}'],
            ]),
            pw.SizedBox(height: 28),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Computer-generated receipt via SocietyConnect (IST)',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(width: 140, height: 1, color: PdfColors.grey600),
                    pw.SizedBox(height: 4),
                    pw.Text(d.authorizedSignature, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  Future<Uint8List> buildRentReceiptPdf(RentReceiptPdfData d) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.indigo700, width: 1.5),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'HOUSE RENT RECEIPT',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.indigo800,
                    ),
                  ),
                  pw.Text(
                    'Receipt No: ${d.receiptNumber}',
                    style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              'Received with thanks from ${d.tenantName} a sum of Rs. ${d.rentAmount.toStringAsFixed(2)} towards residential rent for Flat ${d.flatNumber}, ${d.propertyAddress} for the period ${d.rentPeriod}.',
              style: const pw.TextStyle(fontSize: 11, lineSpacing: 4),
            ),
            pw.SizedBox(height: 16),
            _keyValueTable([
              ['Receipt Number', d.receiptNumber],
              ['Landlord / Owner Name', d.landlordName],
              ['Tenant Name', d.tenantName],
              ['Flat Number', d.flatNumber],
              ['Property Address', d.propertyAddress],
              ['Rent Period', d.rentPeriod],
              ['Payment Date', Formatters.dateIst(d.paymentDate)],
              ['Payment Method', d.paymentMethod.toUpperCase()],
              ['Rent Amount (INR)', 'Rs. ${d.rentAmount.toStringAsFixed(2)}'],
            ]),
            pw.SizedBox(height: 36),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Note: Separate from Society Maintenance Receipts.',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(width: 150, height: 1, color: PdfColors.grey600),
                    pw.SizedBox(height: 4),
                    pw.Text('Landlord: ${d.landlordName}', style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  Future<Uint8List> buildFinancialReportPdf({
    required String title,
    required String societyName,
    required List<String> headers,
    required List<List<String>> rows,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => [
          pw.Text(societyName, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text(title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.teal800)),
          pw.SizedBox(height: 4),
          pw.Text('Generated: ${Formatters.dateTimeIst(DateTime.now())}', style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
            cellStyle: const pw.TextStyle(fontSize: 9),
          ),
        ],
      ),
    );
    return doc.save();
  }

  pw.Widget _keyValueTable(List<List<String>> pairs) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300),
      columnWidths: {
        0: const pw.FlexColumnWidth(2),
        1: const pw.FlexColumnWidth(3),
      },
      children: pairs.map((pair) {
        return pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.all(8),
              child: pw.Text(pair[0], style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.all(8),
              child: pw.Text(pair[1], style: const pw.TextStyle(fontSize: 10)),
            ),
          ],
        );
      }).toList(),
    );
  }

  Future<void> printPdf(Uint8List bytes, String jobName) async {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: jobName);
  }

  Future<File> saveAndSharePdf(Uint8List bytes, String fileName) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: fileName);
    return file;
  }
}
