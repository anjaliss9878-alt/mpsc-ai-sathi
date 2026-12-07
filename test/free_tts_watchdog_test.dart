import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/free_tts_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');

  testWidgets('missing speech completion callback releases the narration', (
    tester,
  ) async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'getVoices') return <Object>[];
          return 1;
        });
    final engine = FreeTtsEngine();
    var completed = false;
    final speaking = engine.speakAndWait('test').then((_) => completed = true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(completed, isTrue);
    expect(calls, contains('speak'));
    expect(calls.where((method) => method == 'stop').length, greaterThan(1));
    await speaking;
    await engine.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('stop during initialization prevents late speech', (
    tester,
  ) async {
    final voices = Completer<Object>();
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'getVoices') return voices.future;
          return 1;
        });
    final engine = FreeTtsEngine();
    final speaking = engine.speakAndWait('cancelled');
    await tester.pump();
    expect(calls, contains('getVoices'));
    await engine.stop();
    voices.complete(<Object>[]);
    await tester.pump();
    await speaking;
    expect(calls, isNot(contains('speak')));
    await engine.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('paused speech does not expire until resumed', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getVoices') return <Object>[];
          return 1;
        });
    final engine = FreeTtsEngine();
    var completed = false;
    final speaking = engine.speakAndWait('test').then((_) => completed = true);
    await tester.pump();
    await engine.pause();
    await tester.pump(const Duration(seconds: 20));
    expect(completed, isFalse);
    await engine.resume();
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(completed, isTrue);
    await speaking;
    await engine.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
}
