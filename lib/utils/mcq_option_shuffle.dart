import 'dart:convert';

import 'package:crypto/crypto.dart';

const _legacyFixedOptions = [
  'वरील सर्व',
  'यापैकी नाही',
  'वरीलपैकी सर्व',
];

const _positionDependentOptions = [
  ..._legacyFixedOptions,
  'all of the above',
  'none of the above',
];

List<int> shuffledMcqOptionIndices(
  List<String> options, {
  required String seed,
  bool legacyImportOrder = false,
}) {
  final bytes = sha256.convert(utf8.encode(seed)).bytes;
  final legacyFixed = legacyImportOrder
      ? options.indexWhere(
          (option) => _legacyFixedOptions.any(option.contains),
        )
      : -1;
  final order = [
    for (var i = 0; i < options.length; i++)
      if (i != legacyFixed) i,
    if (legacyFixed >= 0) legacyFixed,
  ];

  void shuffleRange(int start, int end) {
    for (var i = end - 1; i > start; i--) {
      final j = start + bytes[(i - start) % bytes.length] % (i - start + 1);
      final temp = order[i];
      order[i] = order[j];
      order[j] = temp;
    }
  }

  if (legacyImportOrder) {
    // Reimports must not change indices used by existing saved attempts.
    shuffleRange(0, order.length - (legacyFixed >= 0 ? 1 : 0));
    return order;
  }
  var start = 0;
  for (var end = 0; end <= options.length; end++) {
    final fixed = end == options.length ||
        _positionDependentOptions.any(
          (marker) => options[end].toLowerCase().contains(marker),
        );
    if (!fixed) continue;
    shuffleRange(start, end);
    start = end + 1;
  }
  return order;
}
