import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/group_c_content_access.dart';
import 'package:mpsc_combine_ai/services/notes_pdf.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

/// Identifies the student in the PDF watermark. Mobile sign-ups carry a
/// synthetic `<mobile>@mpscaisaarthi.app` email, so their number is shown.
List<String> notesWatermarkLines({
  String? name,
  String? email,
  String? phoneNumber,
}) {
  var contact = email?.trim() ?? '';
  final synthetic = RegExp(r'^(\d{10})@mpscaisaarthi\.app$')
      .firstMatch(contact);
  if (contact.isEmpty || synthetic != null) {
    contact = phoneNumber?.trim() ?? '';
    if (contact.isEmpty && synthetic != null) contact = '+91${synthetic[1]}';
  }
  return [
    if (name != null && name.trim().isNotEmpty) name.trim(),
    if (contact.isNotEmpty) contact,
  ];
}

Future<void> _printNotes(String title, String markdown) async {
  final user = authService.currentUser;
  if (user == null) throw StateError('Sign in to print notes.');
  var name = user.displayName;
  try {
    final profile = await profileRepository.getProfile(user.uid);
    if (profile != null && profile.name.trim().isNotEmpty) name = profile.name;
  } catch (error) {
    // The email or mobile number still identifies the student.
    debugPrint('Profile name unavailable for PDF watermark: $error');
  }
  final bytes = await buildNotesPdf(
    title: title,
    markdown: markdown,
    watermarkLines: notesWatermarkLines(
      name: name,
      email: user.email,
      phoneNumber: user.phoneNumber,
    ),
  );
  await Printing.layoutPdf(
    name: title.replaceAll(RegExp(r'[\\/:*?"<>|]+'), ' ').trim(),
    format: PdfPageFormat.a4,
    onLayout: (_) async => bytes,
  );
}

/// "Print / Save as PDF" for students who bought the course; everyone else
/// sees a lock that opens the upgrade offer.
class NotesPrintButton extends StatefulWidget {
  const NotesPrintButton({
    super.key,
    required this.title,
    required this.markdown,
    this.uid,
    this.enabled = true,
    this.canAccessPaidContent,
    this.printNotes = _printNotes,
  });

  final String title;
  final String markdown;
  final String? uid;
  final bool enabled;
  final Future<bool> Function(String uid)? canAccessPaidContent;
  final Future<void> Function(String title, String markdown) printNotes;

  @override
  State<NotesPrintButton> createState() => _NotesPrintButtonState();
}

class _NotesPrintButtonState extends State<NotesPrintButton> {
  late Future<bool> _access = _loadAccess();
  bool _printing = false;

  Future<bool> _loadAccess() async {
    final uid = widget.uid ?? authService.currentUser?.uid;
    if (uid == null || uid.isEmpty) return false;
    return (widget.canAccessPaidContent ??
        groupCContentAccess.canAccessPaidContent)(uid);
  }

  void _refreshAccess() {
    if (mounted) setState(() => _access = _loadAccess());
  }

  Future<void> _print() async {
    setState(() => _printing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.printNotes(widget.title, widget.markdown);
    } catch (error) {
      debugPrint('Notes PDF failed: $error');
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'PDF तयार करता आली नाही. कृपया पुन्हा प्रयत्न करा.\n'
            '(Could not create the PDF. Please try again.)',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _access,
    builder: (context, snapshot) {
      if (_printing || snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(14),
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      if (snapshot.hasError) {
        return IconButton(
          tooltip: 'Could not verify purchase. Tap to retry.',
          onPressed: _refreshAccess,
          icon: const Icon(Icons.refresh_rounded),
        );
      }
      if (snapshot.data != true) {
        return IconButton(
          tooltip: 'Upgrade to Print / Save as PDF',
          onPressed: () =>
              showEnrollmentOffer(context, onVerified: _refreshAccess),
          icon: const Icon(Icons.lock_outline_rounded),
        );
      }
      return IconButton(
        tooltip: 'Print / Save as PDF',
        onPressed: widget.enabled ? _print : null,
        icon: const Icon(Icons.print_outlined),
      );
    },
  );
}
