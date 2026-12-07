import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/theme/app_theme.dart';

void main() {
  group('AppTheme night reading palette', () {
    test('keeps primary and secondary text above WCAG AA contrast', () {
      final theme = AppTheme.dark;
      final surfaces = [
        AppColors.nightBackground,
        AppColors.nightSurface,
        AppColors.nightSurfaceRaised,
      ];

      for (final surface in surfaces) {
        expect(
          _contrastRatio(theme.colorScheme.onSurface, surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(theme.colorScheme.onSurfaceVariant, surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('uses dark slate surfaces instead of pure black', () {
      expect(AppTheme.dark.scaffoldBackgroundColor, AppColors.nightBackground);
      expect(AppColors.nightBackground, isNot(const Color(0xFF000000)));
      expect(AppTheme.dark.brightness, Brightness.dark);
    });
  });

  test('AppThemeController updates and notifies when mode changes', () {
    final controller = AppThemeController();
    var notifications = 0;
    controller.addListener(() => notifications++);

    controller.setNightReadingMode(true);
    expect(controller.isNightReadingMode, isTrue);
    expect(controller.themeMode, ThemeMode.dark);
    expect(notifications, 1);

    controller.setNightReadingMode(true);
    expect(notifications, 1);

    controller.setNightReadingMode(false);
    expect(controller.isNightReadingMode, isFalse);
    expect(controller.themeMode, ThemeMode.light);
    expect(notifications, 2);
    controller.dispose();
  });
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = foreground.computeLuminance();
  final backgroundLuminance = background.computeLuminance();
  final lighter = foregroundLuminance > backgroundLuminance
      ? foregroundLuminance
      : backgroundLuminance;
  final darker = foregroundLuminance > backgroundLuminance
      ? backgroundLuminance
      : foregroundLuminance;
  return (lighter + 0.05) / (darker + 0.05);
}
