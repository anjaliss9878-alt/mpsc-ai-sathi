import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';

Map<String, String> courseQuestionFields(
  String question,
  List<String> options,
  String explanation,
) => {
  'question': question,
  for (var i = 0; i < options.length; i++) 'option$i': options[i],
  'explanation': explanation,
};

Map<String, String> courseQuestionEnglish(
  String question,
  List<String> options,
  String explanation,
  int optionCount,
) => {
  'question': question,
  if (options.length == optionCount)
    for (var i = 0; i < options.length; i++) 'option$i': options[i],
  'explanation': explanation,
};

class TranslatingIndicator extends StatelessWidget {
  const TranslatingIndicator({super.key});
  @override
  Widget build(BuildContext context) => Text(
    'Translating…',
    style: Theme.of(context).textTheme.labelSmall,
  );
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
    controller.resolve(id: widget.id, original: widget.original, english: widget.english)
        .then((value) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _translated = value;
        _loading = false;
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
  Widget build(BuildContext context) => widget.builder(
        context,
        controller.isEnglish ? (_translated ?? widget.original) : widget.original,
        _loading,
      );
}
