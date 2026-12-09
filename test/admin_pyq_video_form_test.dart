import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/pyqs/admin_pyq_video_form_screen.dart';
import 'package:mpsc_combine_ai/services/audit_log_repository.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';

void main() {
  testWidgets('admin video form creates a YouTube video entry', (tester) async {
    final firestore = FakeFirebaseFirestore();
    final repository = PyqVideoRepository(firestore: firestore);
    await tester.pumpWidget(
      MaterialApp(
        home: AdminPyqVideoFormScreen(
          repository: repository,
          auditRepository: AuditLogRepository(firestore: firestore),
        ),
      ),
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Polity PYQ Explanation');
    await tester.enterText(fields.at(1), 'Polity');
    await tester.enterText(fields.at(2), '2024');
    await tester.enterText(fields.at(3), 'Fundamental Rights');
    await tester.enterText(fields.at(4), 'Article 14 answer walkthrough');
    await tester.enterText(
      fields.at(5),
      'https://www.youtube.com/shorts/abc123XYZ00',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = await repository.watchAll().first;
    expect(saved, hasLength(1));
    expect(saved.single.title, 'Polity PYQ Explanation');
    expect(saved.single.subject, 'Polity');
    expect(saved.single.year, 2024);
    expect(saved.single.videoUrl, contains('/shorts/abc123XYZ00'));
  });
}
