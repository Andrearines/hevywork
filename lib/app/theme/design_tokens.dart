import 'package:flutter/material.dart';
import '../../ui/theme/colors.dart';
import '../../ui/layout/screen_breakpoints.dart';

/// Centralized Design Tokens for the Obsidian Kinetic design system.
/// Single source of truth for all visual design decisions.
@immutable
class DesignTokens {
  const DesignTokens();

  // ===========================================================================
  // COLOR TOKENS
  // ===========================================================================

  /// Surface colors (tonal scale)
  static const Color surface = kSurface;
  static const Color surfaceDim = kSurface;
  static const Color surfaceContainerLowest = kSurfaceContainerLowest;
  static const Color surfaceContainerLow = kSurfaceContainerLow;
  static const Color surfaceContainer = kSurfaceContainer;
  static const Color surfaceContainerHigh = kSurfaceContainerHigh;
  static const Color surfaceContainerHighest = kSurfaceContainerHighest;
  static const Color surfaceBright = kSurfaceBright;

  /// Content on surface
  static const Color onSurface = kOnSurface;
  static const Color onSurfaceVariant = kOnSurfaceVariant;
  static const Color onSurfaceMuted = kTextMuted;

  /// Primary actions (white on dark)
  static const Color primary = kPrimary;
  static const Color onPrimary = kOnPrimary;

  /// Secondary actions
  static const Color secondary = kSecondary;
  static const Color onSecondary = kOnPrimary;

  /// Semantic colors
  static const Color error = kError;
  static const Color errorContainer = kErrorContainer;
  static const Color onErrorContainer = kOnErrorContainer;

  static const Color success = kTertiaryContainer;
  static const Color onSuccess = kOnTertiaryContainer;

  static const Color warning = Color(0xFFF5A623); // warm orange
  static const Color warningContainer = Color(0xFF3D2F1A);

  /// Outline / borders
  static const Color outline = kOutline;
  static const Color outlineVariant = kOutlineVariant;
  static const Color divider = kOutlineVariant;

  /// Accent colors
  static const Color oliveAccent = kOliveAccent;

  /// Fatigue gradient colors (continuous 0-1)
  static const Color fatigueCold = Color(0xFF4A90E9);
  static const Color fatigueWarm = Color(0xFFF5A623);
  static const Color fatigueHot = Color(0xFFD0021B);
  static const Color fatigueNoData = Color(0xFF9B9B9B);

  /// Muscle base color (neutral)
  static const Color muscleBase = Color(0xFF292A2D);

  // ===========================================================================
  // TYPOGRAPHY TOKENS
  // ===========================================================================

  static const String fontFamilyDisplay = 'SpaceGrotesk';
  static const String fontFamilyBody = 'Geist';

  /// Text styles matching the design system specification
  static const TextStyle displayLarge = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 44,
    fontWeight: FontWeight.w600,
    height: 48 / 44,
    letterSpacing: -0.04 * 44,
    color: onSurface,
  );

  static const TextStyle headlineLarge = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 32,
    fontWeight: FontWeight.w600,
    height: 38 / 32,
    letterSpacing: -0.03 * 32,
    color: onSurface,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 26,
    fontWeight: FontWeight.w600,
    height: 32 / 26,
    letterSpacing: -0.02 * 26,
    color: onSurface,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 20,
    fontWeight: FontWeight.w500,
    height: 26 / 20,
    letterSpacing: -0.02 * 20,
    color: onSurface,
  );

  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 36,
    fontWeight: FontWeight.w700,
    height: 40 / 36,
    letterSpacing: -0.03 * 36,
    color: onSurface,
  );

  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 26 / 22,
    letterSpacing: -0.02 * 22,
    color: onSurface,
  );

  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamilyBody,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
    letterSpacing: -0.01 * 16,
    color: onSurface,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamilyBody,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
    letterSpacing: -0.01 * 16,
    color: onSurface,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamilyBody,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 20 / 14,
    letterSpacing: -0.005 * 14,
    color: onSurface,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamilyBody,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 16 / 12,
    letterSpacing: 0.04 * 12,
    color: onSurface,
  );

  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamilyBody,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 16 / 12,
    letterSpacing: 0.04 * 12,
    color: onSurface,
  );

  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamilyBody,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 14 / 11,
    letterSpacing: 0.06 * 11,
    color: onSurface,
  );

  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamilyBody,
    fontSize: 10,
    fontWeight: FontWeight.w400,
    height: 14 / 10,
    letterSpacing: 0.02 * 10,
    color: onSurface,
  );

  // ===========================================================================
  // SPACING TOKENS
  // ===========================================================================

  static const double spaceXs = 4.0;   // Micro gap
  static const double spaceSm = 8.0;   // Chip gap, intra-row
  static const double spaceMd = 12.0;  // Card padding, light section gap
  static const double spaceLg = 20.0;  // Primary card/section gap
  static const double spaceXl = 32.0;  // Major block separation

  static const double margin = 16.0;       // Mobile horizontal margin
  static const double marginMd = 24.0;     // Tablet horizontal margin
  static const double gutter = 12.0;       // Mobile grid gutter
  static const double gutterMd = 16.0;     // Tablet grid gutter

  static const double cardPadding = 16.0;
  static const double cardPaddingSm = 12.0;

  // ===========================================================================
  // BORDER RADIUS TOKENS
  // ===========================================================================

  static const double roundedXs = 4.0;    // Checkbox, micro tags
  static const double roundedSm = 8.0;    // Inputs, chips, secondary buttons
  static const double roundedMd = 12.0;   // Exceptional intermediate
  static const double roundedLg = 16.0;   // Exercise cards, charts, body metric cards
  static const double roundedXl = 24.0;   // Bottom sheet/modal top corners
  static const double roundedFull = 999.0; // Stadium/pill shapes

  // ===========================================================================
  // COMPONENT DIMENSIONS
  // ===========================================================================

  static const double touchTargetMin = 48.0;  // Minimum touch target
  static const double touchTargetMinHeight = 44.0;
  static const double buttonHeight = 48.0;
  static const double buttonHeightSm = 44.0;
  static const double inputHeight = 40.0;
  static const double stepperSize = 40.0;
  static const double avatarSize = 64.0;
  static const double avatarSizeSm = 32.0;
  static const double iconSizeSm = 16.0;
  static const double iconSizeMd = 18.0;
  static const double iconSizeLg = 20.0;
  static const double iconSizeXl = 22.0;

  // Bottom nav
  static const double bottomNavHeight = 56.0;
  static const double bottomNavBottomOffset = 20.0;
  static const double bottomNavHorizontalInset = 16.0;

  // App bar
  static const double appBarContentHeight = 64.0;
  static const double appBarBlurSigma = 24.0;

  // Screen breakpoints
  static const double tabletBreakpoint = 600.0;
  static const double contentMaxWidth = 640.0;

  // ===========================================================================
  // ANIMATION TOKENS
  // ===========================================================================

  static const Duration durationFast = Duration(milliseconds: 100);
  static const Duration durationNormal = Duration(milliseconds: 150);
  static const Duration durationMedium = Duration(milliseconds: 200);
  static const Duration durationSlow = Duration(milliseconds: 300);
  static const Duration durationProgress = Duration(milliseconds: 500);
  static const Duration durationShimmer = Duration(milliseconds: 1500);

  static const Curve curveStandard = Curves.easeInOutCubic;
  static const Curve curveFast = Curves.easeOut;
  static const Curve curveSlow = Curves.easeInOut;

  // ===========================================================================
  // ELEVATION / DEPTH (tonal only, no shadows)
  // ===========================================================================

  /// Depth is achieved through tonal layers and hairline borders only.
  /// No elevation, no BoxShadow. (Constitution §7)

  // Layer definitions (for documentation/reference)
  static const Layer floor = Layer(
    backgroundColor: surface,
    borderColor: Colors.transparent,
    description: 'Viewport background',
  );
  static const Layer container = Layer(
    backgroundColor: surfaceContainer,
    borderColor: surfaceContainerHighest,
    borderWidth: 1.0,
    description: 'Exercise cards, charts, routines',
  );
  static const Layer elevated = Layer(
    backgroundColor: surfaceContainerHigh,
    borderColor: surfaceContainerHighest,
    borderWidth: 1.0,
    description: 'Focused inputs, active row, stepper buttons',
  );
  static const Layer modal = Layer(
    backgroundColor: surfaceContainer,
    borderColor: surfaceContainerHighest,
    borderWidth: 1.0,
    description: 'Overlays with backdrop',
  );

  // ===========================================================================
  // ROW STATES
  // ===========================================================================

  static const RowState completedRow = RowState(
    backgroundColor: surfaceContainerLow,
    opacity: 0.7,
    description: 'Fades; eye moves to active row',
  );
  static const RowState activeRow = RowState(
    backgroundColor: surfaceContainerHigh,
    opacity: 1.0,
    description: 'Inputs visible with surfaceVariant background',
  );
  static const RowState pendingRow = RowState(
    backgroundColor: surfaceContainer,
    opacity: 1.0,
    description: 'Placeholder text only',
  );
}

@immutable
class Layer {
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final String description;

  const Layer({
    required this.backgroundColor,
    required this.borderColor,
    this.borderWidth = 0.0,
    required this.description,
  });
}

@immutable
class RowState {
  final Color backgroundColor;
  final double opacity;
  final String description;

  const RowState({
    required this.backgroundColor,
    required this.opacity,
    required this.description,
  });
}

/// Extension for easy access to design tokens in build context
extension DesignTokensExt on BuildContext {
  DesignTokens get tokens => const DesignTokens();

  // Quick color access
  Color get surfaceColor => DesignTokens.surface;
  Color get surfaceContainerColor => DesignTokens.surfaceContainer;
  Color get surfaceContainerHighColor => DesignTokens.surfaceContainerHigh;
  Color get surfaceContainerHighestColor => DesignTokens.surfaceContainerHighest;
  Color get onSurfaceColor => DesignTokens.onSurface;
  Color get onSurfaceVariantColor => DesignTokens.onSurfaceVariant;
  Color get primaryColor => DesignTokens.primary;
  Color get onPrimaryColor => DesignTokens.onPrimary;
  Color get secondaryColor => DesignTokens.secondary;
  Color get errorColor => DesignTokens.error;
  Color get successColor => DesignTokens.success;
  Color get warningColor => DesignTokens.warning;
  Color get outlineColor => DesignTokens.outline;
  Color get outlineVariantColor => DesignTokens.outlineVariant;
  Color get oliveAccentColor => DesignTokens.oliveAccent;
  Color get fatigueColdColor => DesignTokens.fatigueCold;
  Color get fatigueWarmColor => DesignTokens.fatigueWarm;
  Color get fatigueHotColor => DesignTokens.fatigueHot;
  Color get muscleBaseColor => DesignTokens.muscleBase;

  // Quick spacing access
  double get spaceXs => DesignTokens.spaceXs;
  double get spaceSm => DesignTokens.spaceSm;
  double get spaceMd => DesignTokens.spaceMd;
  double get spaceLg => DesignTokens.spaceLg;
  double get spaceXl => DesignTokens.spaceXl;
  double get margin => DesignTokens.margin;
  double get marginMd => DesignTokens.marginMd;
  double get gutter => DesignTokens.gutter;
  double get gutterMd => DesignTokens.gutterMd;
  double get cardPadding => DesignTokens.cardPadding;
  double get cardPaddingSm => DesignTokens.cardPaddingSm;

  // Quick radius access
  double get roundedXs => DesignTokens.roundedXs;
  double get roundedSm => DesignTokens.roundedSm;
  double get roundedMd => DesignTokens.roundedMd;
  double get roundedLg => DesignTokens.roundedLg;
  double get roundedXl => DesignTokens.roundedXl;
  double get roundedFull => DesignTokens.roundedFull;

  // Quick dimension access
  double get touchTargetMin => DesignTokens.touchTargetMin;
  double get buttonHeight => DesignTokens.buttonHeight;
  double get inputHeight => DesignTokens.inputHeight;
  double get stepperSize => DesignTokens.stepperSize;
  double get avatarSize => DesignTokens.avatarSize;

  // Quick duration access
  Duration get durationFast => DesignTokens.durationFast;
  Duration get durationNormal => DesignTokens.durationNormal;
  Duration get durationMedium => DesignTokens.durationMedium;
  Duration get durationSlow => DesignTokens.durationSlow;
  Duration get durationProgress => DesignTokens.durationProgress;
  Duration get durationShimmer => DesignTokens.durationShimmer;

  // Screen classification
  ScreenClass get screenClass => screenClassOf(MediaQuery.sizeOf(this).width);
  WindowSizeClass get windowSizeClass =>
      windowSizeClassOf(MediaQuery.sizeOf(this).width);
  bool get isTablet => screenClass == ScreenClass.tablet;
  bool get isPhone => screenClass == ScreenClass.phone;
  bool get isCompact => windowSizeClass == WindowSizeClass.compact;
  bool get isMedium => windowSizeClass == WindowSizeClass.medium;
  bool get isExpanded => windowSizeClass == WindowSizeClass.expanded;
  bool get isLarge => windowSizeClass == WindowSizeClass.large;
  bool get useNavRail => isMedium;
  bool get useSideNav => isExpanded || isLarge;
  double get horizontalMargin => horizontalMarginOf(screenClass);
  double get adaptiveMargin => adaptiveMarginOf(windowSizeClass);
  double get gridGutter => gutterOf(screenClass);
  double get adaptiveGutter => adaptiveGutterOf(windowSizeClass);
  double get contentMaxWidth => isTablet ? DesignTokens.contentMaxWidth : double.infinity;
}