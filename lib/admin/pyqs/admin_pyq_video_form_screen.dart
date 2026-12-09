import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/widgets/admin_scaffold.dart';
import 'package:mpsc_combine_ai/admin/widgets/confirm_delete_dialog.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/services/audit_log_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';
import 'package:mpsc_combine_ai/utils/student_media.dart';

class AdminPyqVideoFormScreen extends StatefulWidget {
  const AdminPyqVideoFormScreen({
    super.key,
    this.existing,
    this.repository,
    this.auditRepository,
  });

  final PyqVideoItem? existing;
  final PyqVideoRepository? repository;
  final AuditLogRepository? auditRepository;

  @override
  State<AdminPyqVideoFormScreen> createState() =>
      _AdminPyqVideoFormScreenState();
}

class _AdminPyqVideoFormScreenState extends State<AdminPyqVideoFormScreen> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _subject = TextEditingController(
    text: widget.existing?.subject ?? '',
  );
  late final _year = TextEditingController(
    text: widget.existing?.year?.toString() ?? '',
  );
  late final _topic = TextEditingController(text: widget.existing?.topic ?? '');
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final _url = TextEditingController(
    text: widget.existing?.videoUrl ?? '',
  );
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _year.dispose();
    _topic.dispose();
    _description.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final subject = _subject.text.trim();
    final url = _url.text.trim();
    final year = int.tryParse(_year.text.trim());
    if (title.isEmpty || subject.isEmpty || year == null) {
      showAdminMessage(context, 'Enter a title, subject and exam year.');
      return;
    }
    if (youtubeVideoId(url) == null) {
      showAdminMessage(
        context,
        'Enter a valid YouTube watch, youtu.be or Shorts URL.',
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final existing = widget.existing;
      final item =
          existing?.copyWith(
            title: title,
            subject: subject,
            year: year,
            topic: _topic.text.trim(),
            description: _description.text.trim(),
            videoUrl: url,
          ) ??
          PyqVideoItem(
            id: '',
            title: title,
            subject: subject,
            year: year,
            topic: _topic.text.trim(),
            description: _description.text.trim(),
            videoUrl: url,
            order: DateTime.now().millisecondsSinceEpoch,
          );
      final repository = widget.repository ?? pyqVideoRepository;
      late final String id;
      if (widget.existing == null) {
        id = await repository.add(item);
      } else {
        await repository.update(item);
        id = item.id;
      }
      await (widget.auditRepository ?? auditLogRepository).log(
        action: widget.existing == null ? 'create' : 'update',
        module: 'PYQ Videos',
        targetLabel: title,
      );
      if (mounted) Navigator.of(context).pop(id);
    } catch (error) {
      if (mounted) showAdminError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AdminFormScaffold(
    title: widget.existing == null ? 'Add PYQ Video' : 'Edit PYQ Video',
    isSaving: _saving,
    onSave: _save,
    children: [
      TextField(
        controller: _title,
        decoration: const InputDecoration(labelText: 'Title'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _subject,
        decoration: const InputDecoration(labelText: 'Subject'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _year,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Exam Year'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _topic,
        decoration: const InputDecoration(labelText: 'Topic (optional)'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _description,
        minLines: 2,
        maxLines: 5,
        decoration: const InputDecoration(labelText: 'Description'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _url,
        decoration: const InputDecoration(
          labelText: 'YouTube URL',
          hintText: 'youtube.com/watch?v=… · youtu.be/… · youtube.com/shorts/…',
        ),
      ),
    ],
  );
}
