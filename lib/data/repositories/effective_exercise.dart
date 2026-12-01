import 'dart:convert';

import 'package:drift/drift.dart';

import '../local/database.dart';

bool hasEffectiveMuscleOverride(ExercisePreference? preference) {
  return preference != null &&
      preference.target != null &&
      preference.muscleGroup != null &&
      preference.secondaryMuscles != null;
}

Exercise projectEffectiveExercise(
  Exercise exercise,
  ExercisePreference? preference,
) {
  if (exercise.origin == 'custom') return exercise;
  final restSeconds = preference?.restSeconds ?? 90;
  if (!hasEffectiveMuscleOverride(preference)) {
    return exercise.copyWith(restSeconds: restSeconds);
  }
  return exercise.copyWith(
    target: preference!.target!,
    muscleGroup: preference.muscleGroup!,
    secondaryMuscles: Value(preference.secondaryMuscles),
    restSeconds: restSeconds,
  );
}

List<String> decodeSecondaryMuscles(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return [for (final value in decoded) value.toString()];
    }
  } on FormatException {
    return const [];
  }
  return const [];
}
