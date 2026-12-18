import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/excel_service.dart';
import 'secretary_shell_screen.dart';

class SecretaryBulkImportScreen extends ConsumerStatefulWidget {
  const SecretaryBulkImportScreen({super.key, required this.societyId});
  final String societyId;

  @override
  ConsumerState<SecretaryBulkImportScreen> createState() => _SecretaryBulkImportScreenState();
}

class _SecretaryBulkImportScreenState extends ConsumerState<SecretaryBulkImportScreen> {
  final _excelService = const ExcelService();
  String _entityType = 'owners';
  String? _fileName;
  String? _fileExt;
  List<String> _headers = [];
  List<Map<String, dynamic>> _rows = [];
  Map<String, String> _columnMapping = {};
  List<ImportValidationError> _errors = [];
  bool _busy = false;
  String? _statusMessage;

  Future<void> _downloadTemplate() async {
    final bytes = _excelService.buildTemplateXlsx(_entityType);
    await _excelService.saveAndShareBytes(bytes, 'societyconnect_${_entityType}_template.xlsx');
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls', 'csv'],
      withData: true,
    );
    if (res == null || res.files.single.bytes == null) return;

    final file = res.files.single;
    final ext = (file.extension ?? 'xlsx').toLowerCase();
    final parsed = _excelService.parseBytes(bytes: file.bytes!, extension: ext);

    final targetCols = ExcelService.templateColumns[_entityType] ?? [];
    final autoMap = <String, String>{};
    for (final t in targetCols) {
      final match = parsed.headers.firstWhere(
        (h) => h.toLowerCase() == t.toLowerCase(),
        orElse: () => parsed.headers.isNotEmpty ? parsed.headers.first : t,
      );
      autoMap[t] = match;
    }

    final errs = _excelService.validateRows(
      entityType: _entityType,
      rows: parsed.rows,
      mapping: autoMap,
    );

    setState(() {
      _fileName = file.name;
      _fileExt = ext;
      _headers = parsed.headers;
      _rows = parsed.rows;
      _columnMapping = autoMap;
      _errors = errs;
      _statusMessage = null;
    });
  }

  void _revalidate() {
    setState(() {
      _errors = _excelService.validateRows(
        entityType: _entityType,
        rows: _rows,
        mapping: _columnMapping,
      );
    });
  }

  Future<void> _downloadFailedRows() async {
    final csv = _excelService.buildFailedRowsCsv(_errors);
    await _excelService.saveAndShareBytes(
      utf8.encode(csv),
      'failed_rows_${_entityType}_${DateTime.now().millisecondsSinceEpoch}.csv',
    );
  }

  Future<void> _confirmImport() async {
    if (_rows.isEmpty || _errors.isNotEmpty || _fileName == null) return;
    setState(() => _busy = true);
    try {
      final result = await ref.read(secretaryRepoProvider).runBulkImport(
            societyId: widget.societyId,
            entityType: _entityType,
            fileName: _fileName!,
            fileFormat: _fileExt ?? 'xlsx',
            columnMapping: _columnMapping,
            rows: _rows,
            dryRun: false,
          );
      setState(() {
        _statusMessage = 'Import completed: ${result['imported_rows']} records imported safely.';
      });
    } catch (e) {
      setState(() => _statusMessage = 'Import failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetCols = ExcelService.templateColumns[_entityType] ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Bulk Excel / CSV Import')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            value: _entityType,
            decoration: const InputDecoration(labelText: 'Select Import Type'),
            items: ExcelService.templateColumns.keys
                .map((k) => DropdownMenuItem(value: k, child: Text(k.toUpperCase())))
                .toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _entityType = v;
                _rows = [];
                _errors = [];
                _fileName = null;
              });
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _downloadTemplate,
                  icon: const Icon(Icons.download),
                  label: const Text('Download Template'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _pickFile,
                  icon: const Icon(Icons.file_open),
                  label: const Text('Upload XLSX/CSV'),
                ),
              ),
            ],
          ),
          if (_fileName != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('File: $_fileName (${_rows.length} rows)', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    const Text('Map Columns:'),
                    const SizedBox(height: 8),
                    ...targetCols.map((target) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: DropdownButtonFormField<String>(
                            value: _headers.contains(_columnMapping[target]) ? _columnMapping[target] : null,
                            decoration: InputDecoration(labelText: target),
                            items: _headers.map((h) => DropdownMenuItem(value: h, child: Text(h))).toList(),
                            onChanged: (val) {
                              if (val == null) return;
                              _columnMapping[target] = val;
                              _revalidate();
                            },
                          ),
                        )),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_errors.isNotEmpty)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${_errors.length} Validation Errors Detected (Import Blocked)',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      ..._errors.take(10).map((e) => Text('Row ${e.rowNumber} [${e.fieldName}]: ${e.message}')),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _downloadFailedRows,
                        icon: const Icon(Icons.download),
                        label: const Text('Download Failed-Row Report (CSV)'),
                      ),
                    ],
                  ),
                ),
              )
            else
              FilledButton.icon(
                onPressed: _busy ? null : _confirmImport,
                icon: const Icon(Icons.cloud_done),
                label: Text(_busy ? 'Importing...' : 'Confirm & Import ${_rows.length} Validated Records'),
              ),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(_statusMessage!))),
          ],
        ],
      ),
    );
  }
}
