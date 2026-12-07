import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/data/student_onboarding.dart';
import 'package:mpsc_combine_ai/screens/auth/profile_preference_dropdown.dart';

void main() {
  for (final width in [240.0, 320.0, 400.0]) {
    testWidgets('stage dropdown fits and selects at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? selected = 'Exam-Oriented Preparation';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: StatefulBuilder(
                builder: (context, setState) => ProfilePreferenceDropdown(
                  value: selected,
                  decoration: const InputDecoration(
                    labelText: 'Preparation stage',
                    prefixIcon: Icon(Icons.trending_up_rounded),
                  ),
                  items: [
                    for (final stage in kPreparationStageOptions)
                      DropdownMenuItem(value: stage, child: Text(stage)),
                  ],
                  onChanged: (value) => setState(() => selected = value),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Beginner').last);
      await tester.pumpAndSettle();
      expect(selected, 'Beginner');
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exam-Oriented Preparation').last);
      await tester.pumpAndSettle();
      expect(selected, 'Exam-Oriented Preparation');
      expect(tester.takeException(), isNull);
    });
  }
}
