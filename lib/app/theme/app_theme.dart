import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/theme/colors.dart';
import '../../ui/widgets/skeleton/skeleton_theme.dart';
import 'design_tokens.dart';

/// Tema global "Obsidian Kinetic" (docs/designer.md §3, §5, §6, §7 y §14).
ThemeData buildAppTheme() {
  const colorScheme = ColorScheme.dark(
    surface: DesignTokens.surface,
    surfaceContainerLowest: DesignTokens.surfaceContainerLowest,
    surfaceContainerLow: DesignTokens.surfaceContainerLow,
    surfaceContainer: DesignTokens.surfaceContainer,
    surfaceContainerHigh: DesignTokens.surfaceContainerHigh,
    surfaceContainerHighest: DesignTokens.surfaceContainerHighest,
    onSurface: DesignTokens.onSurface,
    onSurfaceVariant: DesignTokens.onSurfaceVariant,
    primary: DesignTokens.primary,
    onPrimary: DesignTokens.onPrimary,
    secondary: DesignTokens.secondary,
    outline: DesignTokens.outline,
    outlineVariant: DesignTokens.outlineVariant,
    error: DesignTokens.error,
    errorContainer: DesignTokens.errorContainer,
    onErrorContainer: DesignTokens.onErrorContainer,
    tertiaryContainer: DesignTokens.success,
    onTertiaryContainer: DesignTokens.onSuccess,
  );

  const textTheme = TextTheme(
    displayLarge: DesignTokens.displayLarge,
    headlineLarge: DesignTokens.headlineLarge,
    headlineMedium: DesignTokens.headlineMedium,
    headlineSmall: DesignTokens.headlineSmall,
    titleLarge: DesignTokens.titleLarge,
    titleMedium: DesignTokens.titleMedium,
    titleSmall: DesignTokens.titleSmall,
    bodyLarge: DesignTokens.bodyLarge,
    bodyMedium: DesignTokens.bodyMedium,
    bodySmall: DesignTokens.bodySmall,
    labelLarge: DesignTokens.labelLarge,
    labelMedium: DesignTokens.labelMedium,
    labelSmall: DesignTokens.labelSmall,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: DesignTokens.surface,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: DesignTokens.surfaceContainerHigh,
    focusColor: DesignTokens.surfaceContainerHigh,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _AppPageTransitionsBuilder(),
        TargetPlatform.iOS: _AppPageTransitionsBuilder(),
        TargetPlatform.macOS: _AppPageTransitionsBuilder(),
        TargetPlatform.linux: _AppPageTransitionsBuilder(),
        TargetPlatform.windows: _AppPageTransitionsBuilder(),
      },
    ),
    iconTheme: const IconThemeData(
      color: DesignTokens.onSurfaceVariant,
      size: DesignTokens.iconSizeLg,
    ),
    dividerColor: DesignTokens.divider,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: DesignTokens.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: DesignTokens.appBarContentHeight,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      iconTheme: IconThemeData(
        color: DesignTokens.onSurface,
        size: DesignTokens.iconSizeLg,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: DesignTokens.primary,
        foregroundColor: DesignTokens.onPrimary,
        disabledBackgroundColor: DesignTokens.surfaceContainerHigh,
        disabledForegroundColor: DesignTokens.outline,
        elevation: 0,
        minimumSize: const Size(DesignTokens.touchTargetMin, DesignTokens.buttonHeight),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        ),
        textStyle: const TextStyle(
          fontFamily: DesignTokens.fontFamilyBody,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.01 * 16,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: DesignTokens.onSurfaceVariant,
        minimumSize: const Size(DesignTokens.touchTargetMin, DesignTokens.buttonHeightSm),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: DesignTokens.onSurface,
        backgroundColor: DesignTokens.surfaceContainerHigh,
        minimumSize: const Size(DesignTokens.touchTargetMin, DesignTokens.buttonHeight),
        side: const BorderSide(color: DesignTokens.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        ),
        textStyle: const TextStyle(
          fontFamily: DesignTokens.fontFamilyBody,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: DesignTokens.surfaceContainerHighest,
      hintStyle: textTheme.bodyMedium?.copyWith(color: DesignTokens.onSurfaceVariant),
      labelStyle: textTheme.bodyMedium?.copyWith(color: DesignTokens.onSurfaceVariant),
      floatingLabelStyle: textTheme.bodyMedium?.copyWith(color: DesignTokens.onSurface),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 12,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        borderSide: const BorderSide(color: DesignTokens.onSurface, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        borderSide: const BorderSide(color: DesignTokens.error, width: 1.5),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      backgroundColor: DesignTokens.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(DesignTokens.roundedSm)),
      ),
      contentTextStyle: TextStyle(
        fontFamily: DesignTokens.fontFamilyBody,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        color: DesignTokens.onSurface,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return DesignTokens.secondary;
        }
        return Colors.transparent;
      }),
      checkColor: WidgetStateProperty.all(DesignTokens.surface),
      side: const BorderSide(
        color: DesignTokens.outlineVariant,
        width: 1.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.roundedXs),
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.compact,
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return DesignTokens.primary;
        }
        return DesignTokens.onSurfaceVariant;
      }),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.compact,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return DesignTokens.primary;
        }
        return DesignTokens.onSurfaceVariant;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return DesignTokens.primary.withValues(alpha: 0.3);
        }
        return DesignTokens.surfaceContainerHighest;
      }),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    ),
    extensions: const [HevyColors.dark, SkeletonTheme.standard],
  );
}

/// 200ms cross-fade used for every route push/pop.
class _AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const _AppPageTransitionsBuilder();

  @override
  Duration get transitionDuration => DesignTokens.durationMedium;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: DesignTokens.curveStandard,
      reverseCurve: DesignTokens.curveStandard,
    );
    return FadeTransition(opacity: curved, child: child);
  }
}

/// Colores semánticos sin equivalente en `ColorScheme` (designer.md §2.4).
/// Uso: `Theme.of(context).extension<HevyColors>()!.oliveAccent`.
@immutable
class HevyColors extends ThemeExtension<HevyColors> {
  const HevyColors({required this.oliveAccent, required this.surfaceBright});

  final Color oliveAccent;
  final Color surfaceBright;

  static const dark = HevyColors(
    oliveAccent: kOliveAccent,
    surfaceBright: kSurfaceBright,
  );

  @override
  HevyColors copyWith({Color? oliveAccent, Color? surfaceBright}) {
    return HevyColors(
      oliveAccent: oliveAccent ?? this.oliveAccent,
      surfaceBright: surfaceBright ?? this.surfaceBright,
    );
  }

  @override
  HevyColors lerp(HevyColors? other, double t) {
    if (other is! HevyColors) return this;
    return HevyColors(
      oliveAccent: Color.lerp(oliveAccent, other.oliveAccent, t)!,
      surfaceBright: Color.lerp(surfaceBright, other.surfaceBright, t)!,
    );
  }
}
