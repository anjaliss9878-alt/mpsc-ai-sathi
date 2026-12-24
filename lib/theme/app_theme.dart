import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';

class AppTheme {
  static ThemeData get light => _buildTheme(
        brightness: Brightness.light,
        primary: AppColors.navy,
        secondary: AppColors.sky,
        background: AppColors.background,
        surface: AppColors.cardWhite,
        onSurface: AppColors.textPrimary,
        onSurfaceVariant: AppColors.textSecondary,
      );

  static ThemeData get adminLight => _buildTheme(
        brightness: Brightness.light,
        primary: AppColors.navy,
        secondary: AppColors.orange,
        background: AppColors.background,
        surface: AppColors.cardWhite,
        onSurface: AppColors.textPrimary,
        onSurfaceVariant: AppColors.textSecondary,
      );

  static ThemeData get dark => _buildTheme(
        brightness: Brightness.dark,
        primary: AppColors.nightSky,
        secondary: AppColors.nightOrange,
        background: AppColors.nightBackground,
        surface: AppColors.nightSurface,
        onSurface: AppColors.nightTextPrimary,
        onSurfaceVariant: AppColors.nightTextSecondary,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color primary,
    required Color secondary,
    required Color background,
    required Color surface,
    required Color onSurface,
    required Color onSurfaceVariant,
  }) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
    ).copyWith(
      primary: primary,
      onPrimary: brightness == Brightness.dark ? AppColors.navyDark : Colors.white,
      secondary: secondary,
      onSecondary: brightness == Brightness.dark ? AppColors.navyDark : Colors.white,
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      surfaceContainerHighest: brightness == Brightness.dark
          ? AppColors.nightSurfaceRaised
          : AppColors.skySoft,
      outline: onSurfaceVariant,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      textTheme: ThemeData(brightness: brightness).textTheme.apply(
            bodyColor: onSurface,
            displayColor: onSurface,
          ),
      appBarTheme: AppBarTheme(
        backgroundColor:
            brightness == Brightness.dark ? AppColors.nightSurface : AppColors.navy,
        foregroundColor: brightness == Brightness.dark ? onSurface : Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: brightness == Brightness.dark ? 0 : 2,
        shadowColor: AppColors.navy.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.dark
            ? AppColors.nightSurfaceRaised
            : Colors.white,
        hintStyle: TextStyle(color: onSurfaceVariant),
        labelStyle: TextStyle(color: onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor:
            brightness == Brightness.dark ? AppColors.nightSurfaceRaised : AppColors.navy,
        contentTextStyle: const TextStyle(color: Colors.white),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: primary,
        unselectedItemColor: onSurfaceVariant,
        type: BottomNavigationBarType.fixed,
        elevation: brightness == Brightness.dark ? 0 : 12,
      ),
      dividerTheme: DividerThemeData(color: colorScheme.outlineVariant),
      dialogTheme: DialogThemeData(backgroundColor: surface),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primary;
          return onSurfaceVariant;
        }),
      ),
    );
  }
}

class AppThemeController extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;
  bool get isNightReadingMode => _themeMode == ThemeMode.dark;

  void setNightReadingMode(bool enabled) {
    final nextMode = enabled ? ThemeMode.dark : ThemeMode.light;
    if (_themeMode == nextMode) return;
    _themeMode = nextMode;
    notifyListeners();
  }
}

class AppThemeScope extends InheritedNotifier<AppThemeController> {
  const AppThemeScope({
    super.key,
    required AppThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppThemeScope>();
    assert(scope != null, 'AppThemeScope is missing above this context.');
    return scope!.notifier!;
  }
}

class NightReadingModeSwitch extends StatelessWidget {
  const NightReadingModeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppThemeScope.of(context);
    return SwitchListTile.adaptive(
      secondary: Icon(
        controller.isNightReadingMode
            ? Icons.dark_mode_rounded
            : Icons.menu_book_rounded,
      ),
      title: const Text('Night Reading Mode'),
      subtitle: const Text('Use softer slate colors for comfortable reading'),
      value: controller.isNightReadingMode,
      onChanged: controller.setNightReadingMode,
    );
  }
}

class NightReadingModeButton extends StatelessWidget {
  const NightReadingModeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppThemeScope.of(context);
    return IconButton(
      tooltip: controller.isNightReadingMode
          ? 'Turn off Night Reading Mode'
          : 'Turn on Night Reading Mode',
      icon: Icon(
        controller.isNightReadingMode
            ? Icons.light_mode_rounded
            : Icons.dark_mode_rounded,
      ),
      onPressed: () => controller.setNightReadingMode(
        !controller.isNightReadingMode,
      ),
    );
  }
}
