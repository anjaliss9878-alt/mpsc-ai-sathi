import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:mpsc_combine_ai/widgets/notes_markdown.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const kNotesPdfBrand = 'MPSC AI SAARTHI';
const kNotesPdfFont = 'NotoSansDevanagari';

const _dpi = 150.0;
const _margin = 40.0;
const _top = 48.0;
const _bottom = 52.0;
final _pageWidth = PdfPageFormat.a4.width;
final _pageHeight = PdfPageFormat.a4.height;
final _width = _pageWidth - 2 * _margin;
final _height = _pageHeight - _top - _bottom;

const _navy = Color(0xFF173B60);
const _ink = Color(0xFF1B1F24);
const _rule = Color(0xFFB7C4D3);
const _shade = Color(0xFFEAF2FB);
const _body = TextStyle(
  fontFamily: kNotesPdfFont,
  fontSize: 11,
  height: 1.5,
  color: _ink,
);

/// Builds an A4 PDF of revision notes with a watermark on every page.
///
/// The `pdf` package cannot shape Devanagari (matras and conjuncts break), so
/// Flutter's text engine lays out each page, which is embedded as an image.
Future<Uint8List> buildNotesPdf({
  required String title,
  required String markdown,
  required List<String> watermarkLines,
  Future<ui.Image?> Function(Uri uri) loadImage = _loadNetworkImage,
}) async {
  final nodes = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  ).parseLines(const LineSplitter().convert(prepareNotesMarkdown(markdown)));
  final composer = _Composer(loadImage);
  composer.addText(
    [TextSpan(text: title)],
    _body.copyWith(fontSize: 20, fontWeight: FontWeight.w700, color: _navy),
    keepWithNext: true,
  );
  await composer.addNodes(nodes, _body);

  final pages = _paginate(composer.blocks);
  final document = pw.Document(title: title, author: kNotesPdfBrand);
  for (var i = 0; i < pages.length; i++) {
    final image = await _rasterize(
      pages[i],
      pageLabel: '${i + 1} / ${pages.length}',
      watermarkLines: watermarkLines,
    );
    final pdfImage = PdfImage(
      document.document,
      image: image.rgb,
      width: image.width,
      height: image.height,
      alpha: false,
    );
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) =>
            pw.Image(pw.ImageProxy(pdfImage), fit: pw.BoxFit.fill),
      ),
    );
  }
  for (final image in composer.images) {
    image.dispose();
  }
  return document.save();
}

class _Block {
  _Block({
    required this.height,
    required this.paint,
    this.breaks = const [],
    this.spaceBefore = 7,
    this.keepWithNext = false,
  });

  final double height;
  final void Function(Canvas canvas) paint;

  /// Offsets at which the block can continue on the next page.
  final List<double> breaks;
  final double spaceBefore;
  final bool keepWithNext;
}

class _Slice {
  const _Slice(this.block, this.from, this.to, this.y);

  final _Block block;
  final double from;
  final double to;
  final double y;
}

class _Composer {
  _Composer(this.loadImage);

  final Future<ui.Image?> Function(Uri uri) loadImage;
  final blocks = <_Block>[];
  final images = <ui.Image>[];

  static const _blockTags = {
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'p',
    'ul',
    'ol',
    'table',
    'blockquote',
    'pre',
    'hr',
  };

  Future<void> addNodes(
    List<md.Node> nodes,
    TextStyle style, {
    double indent = 0,
  }) async {
    final spans = <InlineSpan>[];
    void flush() {
      if (spans.map((s) => s.toPlainText()).join().trim().isNotEmpty) {
        addText([...spans], style, indent: indent);
      }
      spans.clear();
    }

    Future<void> inline(md.Node node, TextStyle current) async {
      if (node is! md.Element) {
        spans.add(TextSpan(text: node.textContent, style: current));
      } else if (node.tag == 'img') {
        flush();
        await _addImage(node, indent);
      } else if (node.tag == 'br') {
        spans.add(TextSpan(text: '\n', style: current));
      } else if (node.tag == 'input') {
        final checked = node.attributes['checked'] != null;
        spans.add(TextSpan(text: checked ? '☑ ' : '☐ ', style: current));
      } else {
        final next = _inlineStyle(node.tag, current);
        for (final child in node.children ?? const <md.Node>[]) {
          await inline(child, next);
        }
      }
    }

    for (final node in nodes) {
      if (node is! md.Element || !_blockTags.contains(node.tag)) {
        await inline(node, style);
        continue;
      }
      flush();
      final children = node.children ?? const <md.Node>[];
      switch (node.tag) {
        case 'p':
          await addNodes(children, style, indent: indent);
        case 'ul' || 'ol':
          var number = int.tryParse(node.attributes['start'] ?? '') ?? 1;
          for (final item in children.whereType<md.Element>()) {
            final marker = node.tag == 'ol' ? '${number++}.' : '•';
            final first = blocks.length;
            await addNodes(
              item.children ?? const [],
              style,
              indent: indent + 18,
            );
            if (blocks.length > first) _addMarker(first, marker, style, indent);
          }
        case 'blockquote':
          await addNodes(
            children,
            style.copyWith(color: _navy),
            indent: indent + 14,
          );
        case 'table':
          _addTable(node, style, indent);
        case 'pre':
          addText(
            [TextSpan(text: node.textContent.trimRight())],
            style.copyWith(fontSize: 10, backgroundColor: _shade),
            indent: indent,
          );
        case 'hr':
          blocks.add(
            _Block(
              height: 1,
              paint: (canvas) => canvas.drawLine(
                Offset(indent, 0),
                Offset(_width, 0),
                Paint()..color = _rule,
              ),
            ),
          );
        default:
          final level = int.parse(node.tag.substring(1));
          addText(
            [TextSpan(text: node.textContent)],
            style.copyWith(
              fontSize: const [18.0, 15.0, 13.0, 12.0, 11.0, 11.0][level - 1],
              fontWeight: FontWeight.w700,
              color: _navy,
              height: 1.35,
            ),
            indent: indent,
            spaceBefore: 12,
            keepWithNext: true,
            band: level == 2,
          );
      }
    }
    flush();
  }

  TextStyle _inlineStyle(String tag, TextStyle style) => switch (tag) {
    'strong' => style.copyWith(fontWeight: FontWeight.w700),
    'em' => style.copyWith(fontStyle: FontStyle.italic),
    'del' => style.copyWith(decoration: TextDecoration.lineThrough),
    'code' => style.copyWith(backgroundColor: _shade),
    'a' => style.copyWith(color: const Color(0xFF1D5FA8)),
    _ => style,
  };

  TextPainter _painter(InlineSpan span, double width) => TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
  )..layout(minWidth: width, maxWidth: width);

  List<(double, double)> _lines(TextPainter painter) => [
    for (final line in painter.computeLineMetrics())
      (line.baseline - line.ascent, line.baseline + line.descent),
  ];

  void addText(
    List<InlineSpan> spans,
    TextStyle style, {
    double indent = 0,
    double spaceBefore = 7,
    bool keepWithNext = false,
    bool band = false,
  }) {
    final inset = band ? 10.0 : 0.0;
    final pad = band ? 4.0 : 0.0;
    final painter = _painter(
      TextSpan(style: style, children: spans),
      _width - indent - inset,
    );
    final height = painter.height + 2 * pad;
    blocks.add(
      _Block(
        height: height,
        spaceBefore: spaceBefore,
        keepWithNext: keepWithNext,
        breaks: [for (final (_, bottom) in _lines(painter)) bottom + pad],
        paint: (canvas) {
          if (band) {
            canvas.drawRect(
              Rect.fromLTRB(indent, 0, _width, height),
              Paint()..color = _shade,
            );
            canvas.drawRect(
              Rect.fromLTWH(indent, 0, 3, height),
              Paint()..color = const Color(0xFF3977B5),
            );
          }
          painter.paint(canvas, Offset(indent + inset, pad));
        },
      ),
    );
  }

  void _addMarker(int index, String marker, TextStyle style, double indent) {
    final block = blocks[index];
    final painter = TextPainter(
      text: TextSpan(text: marker, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    blocks[index] = _Block(
      height: block.height,
      breaks: block.breaks,
      spaceBefore: 3,
      keepWithNext: block.keepWithNext,
      paint: (canvas) {
        painter.paint(canvas, Offset(indent + 2, 0));
        block.paint(canvas);
      },
    );
  }

  Future<void> _addImage(md.Element node, double indent) async {
    final uri = Uri.tryParse(node.attributes['src'] ?? '');
    final image =
        uri != null && (uri.scheme == 'https' || uri.scheme == 'http')
        ? await loadImage(uri)
        : null;
    if (image == null) {
      final alt = node.attributes['alt']?.trim() ?? '';
      addText(
        [TextSpan(text: '[चित्र: ${alt.isEmpty ? 'उपलब्ध नाही' : alt}]')],
        _body.copyWith(color: _navy),
        indent: indent,
      );
      return;
    }
    images.add(image);
    final scale = math.min(
      1.0,
      math.min((_width - indent) / image.width, 360 / image.height),
    );
    final size = Size(image.width * scale, image.height * scale);
    blocks.add(
      _Block(
        height: size.height,
        paint: (canvas) => canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          Offset(indent, 0) & size,
          Paint()..filterQuality = FilterQuality.high,
        ),
      ),
    );
  }

  void _addTable(md.Element table, TextStyle style, double indent) {
    final rows = <(bool, List<md.Element>)>[];
    for (final section in table.children!.whereType<md.Element>()) {
      for (final row in section.children!.whereType<md.Element>()) {
        rows.add((
          section.tag == 'thead',
          row.children!.whereType<md.Element>().toList(),
        ));
      }
    }
    if (rows.isEmpty) return;
    final count = rows.map((row) => row.$2.length).reduce(math.max);
    if (count == 0) return;

    InlineSpan span(md.Node node, TextStyle current) {
      if (node is! md.Element) {
        return TextSpan(text: node.textContent, style: current);
      }
      if (node.tag == 'br') return TextSpan(text: '\n', style: current);
      if (node.tag == 'img') {
        return TextSpan(text: node.attributes['alt'] ?? '', style: current);
      }
      final next = _inlineStyle(node.tag, current);
      return TextSpan(
        children: [for (final child in node.children ?? []) span(child, next)],
      );
    }

    final cells = [
      for (final (header, row) in rows)
        [
          for (var i = 0; i < count; i++)
            TextSpan(
              style: style.copyWith(
                fontSize: 10,
                fontWeight: header ? FontWeight.w700 : null,
              ),
              children: [
                if (i < row.length)
                  for (final child in row[i].children ?? <md.Node>[])
                    span(child, const TextStyle()),
              ],
            ),
        ],
    ];

    const pad = 5.0;
    final total = _width - indent;
    final natural = List.filled(count, 24.0);
    final minimum = List.filled(count, 24.0);
    for (final row in cells) {
      for (var i = 0; i < count; i++) {
        final painter = TextPainter(
          text: row[i],
          textDirection: TextDirection.ltr,
        )..layout();
        natural[i] = math.max(natural[i], painter.maxIntrinsicWidth + 2 * pad);
        minimum[i] = math.max(minimum[i], painter.minIntrinsicWidth + 2 * pad);
        painter.dispose();
      }
    }
    double sum(List<double> values) => values.reduce((a, b) => a + b);
    final wanted = sum(natural);
    final needed = sum(minimum);
    final widths = [
      for (var i = 0; i < count; i++)
        if (wanted <= total)
          natural[i] * total / wanted
        else if (needed >= total)
          minimum[i] * total / needed
        else
          minimum[i] +
              (natural[i] - minimum[i]) *
                  (total - needed) /
                  (wanted - needed),
    ];

    for (var r = 0; r < cells.length; r++) {
      final header = rows[r].$1;
      final painters = [
        for (var i = 0; i < count; i++)
          _painter(cells[r][i], math.max(1, widths[i] - 2 * pad)),
      ];
      final height =
          painters.map((p) => p.height).reduce(math.max) + 2 * pad;
      final lines = [for (final p in painters) ..._lines(p)];
      blocks.add(
        _Block(
          height: height,
          spaceBefore: r == 0 ? 9 : 0,
          keepWithNext: header,
          // Only rows taller than a page are split, between text lines.
          breaks: height <= _height
              ? const []
              : ([
                  for (final (_, bottom) in lines)
                    if (!lines.any(
                      (l) => l.$1 + 0.5 < bottom && bottom < l.$2 - 0.5,
                    ))
                      bottom + pad,
                ]..sort()),
          paint: (canvas) {
            var x = indent;
            final border = Paint()
              ..color = _rule
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.6;
            for (var i = 0; i < count; i++) {
              final rect = Rect.fromLTWH(x, 0, widths[i], height);
              if (header) canvas.drawRect(rect, Paint()..color = _shade);
              canvas.drawRect(rect, border);
              painters[i].paint(canvas, Offset(x + pad, pad));
              x += widths[i];
            }
          },
        ),
      );
    }
  }
}

List<List<_Slice>> _paginate(List<_Block> blocks) {
  final pages = <List<_Slice>>[[]];
  var y = 0.0;
  void newPage() {
    pages.add([]);
    y = 0;
  }

  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i];
    if (block.keepWithNext && y > 0 && i + 1 < blocks.length) {
      final next = blocks[i + 1];
      final needed =
          block.spaceBefore +
          block.height +
          next.spaceBefore +
          math.min(next.height, 48);
      if (y + needed > _height) newPage();
    }
    var from = 0.0;
    while (true) {
      final gap = y == 0 || from > 0 ? 0.0 : block.spaceBefore;
      final remaining = _height - y - gap;
      if (block.height - from <= remaining) {
        pages.last.add(_Slice(block, from, block.height, y + gap));
        y += gap + block.height - from;
        break;
      }
      var cut = block.breaks
          .where((b) => b > from && b - from <= remaining)
          .lastOrNull;
      if (cut == null) {
        if (y > 0) {
          newPage();
          continue;
        }
        cut = from + remaining;
      }
      pages.last.add(_Slice(block, from, cut, y + gap));
      from = cut;
      newPage();
    }
  }
  return pages;
}

Future<({Uint8List rgb, int width, int height})> _rasterize(
  List<_Slice> slices, {
  required String pageLabel,
  required List<String> watermarkLines,
}) async {
  const scale = _dpi / 72;
  final width = (_pageWidth * scale).round();
  final height = (_pageHeight * scale).round();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  canvas.drawRect(
    // Overdraw so the rounded-up last pixel row is fully white.
    Rect.fromLTWH(0, 0, _pageWidth + 1, _pageHeight + 1),
    Paint()..color = const Color(0xFFFFFFFF),
  );

  for (final slice in slices) {
    canvas.save();
    canvas.translate(_margin, _top + slice.y);
    canvas.clipRect(
      Rect.fromLTRB(-2, 0, _width + 2, slice.to - slice.from),
    );
    canvas.translate(0, -slice.from);
    slice.block.paint(canvas);
    canvas.restore();
  }

  final footer = _body.copyWith(fontSize: 8.5, color: const Color(0xFF6B7785));
  final footerY = _pageHeight - _bottom + 18;
  canvas.drawLine(
    Offset(_margin, footerY - 4),
    Offset(_pageWidth - _margin, footerY - 4),
    Paint()..color = _rule,
  );
  TextPainter label(String text) => TextPainter(
    text: TextSpan(text: text, style: footer),
    textDirection: TextDirection.ltr,
  )..layout();
  label(kNotesPdfBrand).paint(canvas, Offset(_margin, footerY));
  final number = label(pageLabel);
  number.paint(
    canvas,
    Offset(_pageWidth - _margin - number.width, footerY),
  );

  // Painted last so tables and images cannot hide it.
  final watermark = TextPainter(
    text: TextSpan(
      style: _body.copyWith(
        fontSize: 40,
        fontWeight: FontWeight.w700,
        color: _navy.withValues(alpha: 0.09),
      ),
      children: [
        const TextSpan(text: kNotesPdfBrand),
        for (final line in watermarkLines)
          TextSpan(
            text: '\n$line',
            style: const TextStyle(fontSize: 18),
          ),
      ],
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: _pageHeight * 0.7);
  canvas.save();
  canvas.translate(_pageWidth / 2, _pageHeight / 2);
  canvas.rotate(-math.pi / 4);
  watermark.paint(
    canvas,
    Offset(-watermark.width / 2, -watermark.height / 2),
  );
  canvas.restore();

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData();
  picture.dispose();
  image.dispose();
  final rgba = data!.buffer.asUint8List();
  final rgb = Uint8List(width * height * 3);
  for (var i = 0, j = 0; j < rgb.length; i += 4, j += 3) {
    rgb[j] = rgba[i];
    rgb[j + 1] = rgba[i + 1];
    rgb[j + 2] = rgba[i + 2];
  }
  return (rgb: rgb, width: width, height: height);
}

Future<ui.Image?> _loadNetworkImage(Uri uri) {
  final result = Completer<ui.Image?>();
  final stream = NetworkImage(uri.toString()).resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!result.isCompleted) result.complete(info.image.clone());
      info.dispose();
    },
    onError: (error, stackTrace) {
      if (!result.isCompleted) result.complete(null);
    },
  );
  stream.addListener(listener);
  return result.future
      .timeout(const Duration(seconds: 15), onTimeout: () => null)
      .whenComplete(() => stream.removeListener(listener));
}
