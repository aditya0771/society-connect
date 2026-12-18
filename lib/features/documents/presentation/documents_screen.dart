import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/widgets/common_widgets.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, required this.societyId, required this.canUpload});
  final String societyId;
  final bool canUpload;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  Future<void> _uploadDocument() async {
    final picked = await FilePicker.platform.pickFiles(withData: true);
    if (picked == null || picked.files.single.bytes == null) return;
    final file = picked.files.single;
    final path = '${widget.societyId}/${DateTime.now().millisecondsSinceEpoch}_${file.name}';
    await SupabaseService.client.storage.from('society-documents').uploadBinary(path, file.bytes!);
    final uid = SupabaseService.client.auth.currentUser!.id;
    await SupabaseService.client.from('documents').insert({
      'society_id': widget.societyId,
      'category': 'circulars',
      'title': file.name,
      'file_url': path,
      'file_name': file.name,
      'file_size_bytes': file.size,
      'uploaded_by': uid,
    });
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Society Documents')),
      floatingActionButton: widget.canUpload
          ? FloatingActionButton.extended(
              onPressed: _uploadDocument,
              icon: const Icon(Icons.upload_file),
              label: const Text('Upload Document'),
            )
          : null,
      body: FutureBuilder<List<dynamic>>(
        future: SupabaseService.client
            .from('documents')
            .select('*')
            .eq('society_id', widget.societyId)
            .isFilter('deleted_at', null)
            .order('created_at', ascending: false),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data ?? [];
          if (docs.isEmpty) {
            return const EmptyStateView(
              icon: Icons.folder_open,
              title: 'No Documents',
              message: 'Bylaws, AGM minutes, audit reports, and circulars appear here.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final d = docs[i] as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(d['title'] as String),
                  subtitle: Text((d['category'] as String).replaceAll('_', ' ').toUpperCase()),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
