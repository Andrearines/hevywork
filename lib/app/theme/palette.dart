import 'package:flutter/material.dart';

// Paleta "Obsidian Kinetic" (docs/designer.md §2). Fuente única de verdad
// de los colores: el tema global y las vistas la leen de aquí.
// Estos valores son reexportados desde DesignTokens para compatibilidad.

const Color kSurface = Color(0xFF121316);
const Color kSurface1 = Color(0xFF1E2024); // surface-1 (deprecated, use tokens)
const Color kSurface2 = Color(0xFF282A2F); // surface-2 (deprecated, use tokens)
const Color kTonalBorder = Color(0xFF32353B); // tonal-border (deprecated)
const Color kSurfaceContainerLowest = Color(0xFF0D0E11);
const Color kSurfaceContainerLow = Color(0xFF1B1B1F);
const Color kSurfaceContainer = Color(0xFF1F1F23);
const Color kSurfaceContainerHigh = Color(0xFF292A2D);
const Color kSurfaceContainerHighest = Color(0xFF343538);
const Color kSurfaceBright = Color(0xFF38393C);
const Color kOnSurface = Color(0xFFE3E2E6);
const Color kTextSecondary = Color(0xFFE4E4E7); // text-secondary
const Color kTextMuted = Color(0xFF9E9EA7); // text-muted
const Color kOnSurfaceVariant = Color(0xFF9E9EA7); // text-muted
const Color kPrimary = Color(0xFFFFFFFF);
const Color kOnPrimary = Color(0xFF2F3131);
const Color kSecondary = Color(0xFFC6C6C9);
const Color kOutline = Color(0xFF8E9192);
const Color kOutlineVariant = Color(0xFF32353B); // tonal-border
const Color kError = Color(0xFFFFB4AB);
const Color kErrorContainer = Color(0xFF93000A);
const Color kOnErrorContainer = Color(0xFFFFDAD6);
const Color kTertiaryContainer = Color(0xFFD7E7D8);
const Color kOnTertiaryContainer = Color(0xFF59685C);

// Color semántico fuera de ColorScheme (docs/designer.md §2.4).
const Color kOliveAccent = Color(0xFF849386);

// Fatigue gradient colors (continuous 0-1)
const Color kFatigueCold = Color(0xFF4A90E9);
const Color kFatigueWarm = Color(0xFFF5A623);
const Color kFatigueHot = Color(0xFFD0021B);
const Color kFatigueNoData = Color(0xFF9B9B9B);

// Muscle base color
const Color kMuscleBase = Color(0xFF292A2D);
