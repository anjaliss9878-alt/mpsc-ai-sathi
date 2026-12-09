import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/pyqs/admin_pyq_video_form_screen.dart';
import 'package:mpsc_combine_ai/admin/widgets/admin_list_tile.dart';
import 'package:mpsc_combine_ai/admin/widgets/admin_scaffold.dart';
import 'package:mpsc_combine_ai/admin/widgets/confirm_delete_dialog.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/services/audit_log_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';
import 'package:mpsc_combine_ai/widgets/async_state_widgets.dart';

class AdminPyqVideosScreen extends StatelessWidget {
  const AdminPyqVideosScreen({
    super.key,
    this.repository,
    this.auditRepository,
  });

  final PyqVideoRepository? repository;
  final AuditLogRepository? auditRepository;

  @override
  Widget build(BuildContext context) {
    final source = repository ?? pyqVideoRepository;
    return AdminScaffold(
      title: 'PYQ Video Manager',
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add PYQ video',
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AdminPyqVideoFormScreen(
              repository: source,
              auditRepository: auditRepository,
            ),
          ),
        ),
        child: const Icon(Icons.add_rounded),
      ),
      body: StreamBuilder<List<PyqVideoItem>>(
        stream: source.watchAll(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ErrorState(
              message: 'Could not load PYQ videos: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) return const LoadingState();
          final videos = snapshot.data!;
          if (videos.isEmpty) {
            return const EmptyState(
              icon: Icons.ondemand_video_outlined,
              message: 'No PYQ videos yet. Tap + to add one.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: videos.length,
            itemBuilder: (context, index) {
              final item = videos[index];
              return AdminListTile(
                title: item.title,
                subtitle: [
                  item.subject,
                  if (item.year != null) '${item.year}',
                  if (item.topic.isNotEmpty) item.topic,
                ].join(' · '),
                icon: Icons.ondemand_video_rounded,
                isActive: item.isStudentVisible,
                onEdit: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdminPyqVideoFormScreen(
                      existing: item,
                      repository: source,
                      auditRepository: auditRepository,
                    ),
                  ),
                ),
                onDelete: () async {
                  if (!await confirmDelete(context, item.title)) return;
                  try {
                    await source.deleteItem(item);
                    await (auditRepository ?? auditLogRepository).log(
                      action: 'delete',
                      module: 'PYQ Videos',
                      targetLabel: item.title,
                    );
                  } catch (error) {
                    if (context.mounted) showAdminError(context, error);
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}
