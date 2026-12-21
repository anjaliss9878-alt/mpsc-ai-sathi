import 'package:flutter/widgets.dart';

/// Non-web builds (Android/iOS) carry no payment UI at all.
class MissionWebOffer extends StatelessWidget {
  const MissionWebOffer({super.key, this.onDark = false});

  final bool onDark;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class MissionPaymentReturnGate extends StatelessWidget {
  const MissionPaymentReturnGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
