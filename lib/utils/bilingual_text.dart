/// Marathi and English renderings of one piece of text.
class BilingualText {
  const BilingualText({this.marathi = '', this.english = ''});

  final String marathi;
  final String english;
}

final _devanagari = RegExp(r'[\u0900-\u097F]');
final _latinLetter = RegExp(r'[A-Za-z]');

enum _LineScript { marathi, english, neutral }

_LineScript _scriptOf(String line) {
  if (_devanagari.hasMatch(line)) return _LineScript.marathi;
  if (_latinLetter.hasMatch(line)) return _LineScript.english;
  return _LineScript.neutral;
}

/// Splits legacy `Marathi\nEnglish` text (one language per line) into its two
/// languages. Single-language text is returned unchanged in the matching
/// field, so it is safe to call on any stored question, option or explanation.
BilingualText splitBilingualText(String text) {
  final lines = [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  if (lines.isEmpty) return const BilingualText();
  final scripts = [for (final line in lines) _scriptOf(line)];
  final marathiLines = scripts.where((s) => s == _LineScript.marathi).length;
  final englishLines = scripts.where((s) => s == _LineScript.english).length;
  final whole = lines.join('\n');
  if (marathiLines == 0 && englishLines == 0) {
    return BilingualText(marathi: whole);
  }
  if (englishLines == 0) return BilingualText(marathi: whole);
  if (marathiLines == 0) return BilingualText(english: whole);

  // Neutral lines (numbers, symbols) follow the language of the line before
  // them, or of the first language line when they lead.
  final resolved = <_LineScript>[];
  var current = scripts.firstWhere((s) => s != _LineScript.neutral);
  for (final script in scripts) {
    if (script != _LineScript.neutral) current = script;
    resolved.add(current);
  }
  final lastMarathi = resolved.lastIndexOf(_LineScript.marathi);
  final firstEnglish = resolved.indexOf(_LineScript.english);
  if (lastMarathi >= firstEnglish) return BilingualText(marathi: whole);
  return BilingualText(
    marathi: [
      for (var i = 0; i < lines.length; i++)
        if (resolved[i] == _LineScript.marathi) lines[i],
    ].join('\n'),
    english: [
      for (var i = 0; i < lines.length; i++)
        if (resolved[i] == _LineScript.english) lines[i],
    ].join('\n'),
  );
}
