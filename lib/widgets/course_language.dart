import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';

export 'package:mpsc_combine_ai/services/content_translator_service.dart'
    show courseQuestionFields, courseQuestionEnglish;

/// Translation progress for the nearest [CourseTranslatedContent].
class CourseTranslationScope extends InheritedWidget {
  const CourseTranslationScope({
    super.key,
    required this.loading,
    required this.failed,
    required this.onRetry,
    required super.child,
  });

  final bool loading;
  final bool failed;
  final VoidCallback onRetry;

  static CourseTranslationScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CourseTranslationScope>();

  @override
  bool updateShouldNotify(CourseTranslationScope old) =>
      loading != old.loading || failed != old.failed;
}

/// Compact status line: "Translating to English..." while the AI translates,
/// and a "Retry English" button when it is unavailable (Marathi is shown).
class TranslatingIndicator extends StatelessWidget {
  const TranslatingIndicator({super.key, this.loadingMessage = 'Translating to English...'});
  final String loadingMessage;

  @override
  Widget build(BuildContext context) {
    final scope = CourseTranslationScope.maybeOf(context);
    final style = Theme.of(context).textTheme.labelSmall;
    if (scope == null) return const SizedBox.shrink();
    if (scope.loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.translate_rounded, size: 14),
            const SizedBox(width: 8),
            Flexible(child: Text(loadingMessage, style: style)),
          ],
        ),
      );
    }
    if (!scope.failed) return const SizedBox.shrink();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('English unavailable · showing Marathi', style: style),
        TextButton(
          onPressed: scope.onRetry,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: const Text('Retry English'),
        ),
      ],
    );
  }
}

class CourseLanguageToggle extends StatelessWidget {
  const CourseLanguageToggle({super.key, this.controller});
  final CourseLanguageController? controller;

  @override
  Widget build(BuildContext context) {
    final state = controller ?? courseLanguageController;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => SegmentedButton<CourseLanguage>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          selectedBackgroundColor: Theme.of(context).colorScheme.primaryContainer,
          selectedForegroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
        segments: const [
          ButtonSegment(value: CourseLanguage.marathi, label: Text('Marathi')),
          ButtonSegment(value: CourseLanguage.english, label: Text('English')),
        ],
        selected: {state.language},
        onSelectionChanged: (value) => state.select(value.single),
      ),
    );
  }
}

/// Translates user content while resolving known subject names locally.
class CourseDynamicText extends StatelessWidget {
  const CourseDynamicText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => CourseTranslatedContent(
    id: 'dynamic',
    original: {'text': text},
    english: {'text': needsCourseTranslation(localizeCourseText(text))
        ? '' : localizeCourseText(text)},
    builder: (context, translated, loading) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(courseText(translated['text']!), style: style),
        if (!loading) const TranslatingIndicator(),
      ],
    ),
  );
}

class CourseTranslatedContent extends StatefulWidget {
  const CourseTranslatedContent({
    super.key,
    required this.id,
    required this.original,
    required this.english,
    required this.builder,
    this.controller,
  });
  final String id;
  final Map<String, String> original;
  final Map<String, String> english;
  final Widget Function(BuildContext, Map<String, String>, bool) builder;
  final CourseLanguageController? controller;

  @override
  State<CourseTranslatedContent> createState() => _CourseTranslatedContentState();
}

class _CourseTranslatedContentState extends State<CourseTranslatedContent> {
  CourseLanguageController get controller => widget.controller ?? courseLanguageController;
  Map<String, String>? _translated;
  bool _loading = false;
  bool _failed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    controller.addListener(_refresh);
    _refresh();
  }

  @override
  void didUpdateWidget(covariant CourseTranslatedContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? courseLanguageController).removeListener(_refresh);
      controller.addListener(_refresh);
    }
    if (oldWidget.id != widget.id ||
        !mapEquals(oldWidget.original, widget.original) ||
        !mapEquals(oldWidget.english, widget.english) ||
        oldWidget.controller != widget.controller) {
      _refresh();
    }
  }

  void _refresh() {
    final generation = ++_generation;
    _translated = null;
    _loading = false;
    _failed = false;
    if (!controller.isEnglish) {
      if (mounted) setState(() {});
      return;
    }
    final immediate = <String, String>{
      for (final entry in widget.original.entries)
        entry.key: (widget.english[entry.key]?.trim().isNotEmpty == true)
            ? widget.english[entry.key]!
            : entry.value,
    };
    final missing = widget.original.entries.any((e) =>
        needsCourseTranslation(e.value) &&
        widget.english[e.key]?.trim().isNotEmpty != true);
    _translated = immediate;
    if (!missing) {
      if (mounted) setState(() {});
      return;
    }
    _loading = true;
    if (mounted) setState(() {});
    controller
        .translate(id: widget.id, original: widget.original, english: widget.english)
        .catchError((_) => ContentTranslation(fields: immediate, failed: true))
        .then((value) {
          if (!mounted || generation != _generation) return;
          setState(() {
            _translated = value.fields;
            _loading = false;
            _failed = value.failed;
          });
        });
  }

  @override
  void dispose() {
    _generation++;
    controller.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CourseTranslationScope(
    loading: _loading,
    failed: _failed,
    onRetry: _refresh,
    child: widget.builder(
      context,
      controller.isEnglish ? (_translated ?? widget.original) : widget.original,
      _loading,
    ),
  );
}
