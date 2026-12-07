import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/main.dart';

/// Backward-compatible wrapper; all roles now use the shared app and login.
class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MpscCombineApp();
  }
}
