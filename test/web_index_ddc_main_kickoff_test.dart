import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web/index.html lets Flutter bootstrap initialize DDC once', () {
    final html = File('web/index.html').readAsStringSync();
    expect(
      html.contains('<script src="flutter_bootstrap.js" async></script>'),
      isTrue,
    );
    expect(html.contains(r'$dartRunMain'), isFalse);
    expect(html.contains(r'$dartMainTearOffs'), isFalse);
    expect(html.contains('<title>MPSC AI SAARTHI</title>'), isTrue);
    expect(html.contains('icons/Icon-512.png'), isTrue);
  });
}
