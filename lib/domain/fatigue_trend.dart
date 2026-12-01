import 'muscle_fatigue.dart' show FatigueSet, kRecoveredValue, muscleFatigue;

/// Punto de la tendencia: día (medianoche local) y valor de fatiga 0–1.
typedef FatigueTrendPoint = ({DateTime day, double value});

/// Serie diaria de fatiga de los últimos [days] días, terminando hoy. Cada
/// punto reutiliza la semántica de [muscleFatigue] con los objetivos y
/// secundarios recibidos; sin aportes musculares en la ventana devuelve vacío.
List<FatigueTrendPoint> fatigueTrend({
  required List<FatigueSet> sets,
  required int days,
  required DateTime now,
  String? muscle,
}) {
  if (days <= 0) return const [];
  final today = DateTime(now.year, now.month, now.day);
  final windowStart = today.subtract(Duration(days: days - 1));
  final validSets = [
    for (final set in sets)
      if (!set.endedAt.isBefore(windowStart) && !set.endedAt.isAfter(now)) set,
  ];
  if (validSets.isEmpty) return const [];

  final daily = <({DateTime day, Map<String, double> fatigue})>[];
  for (var offset = days - 1; offset >= 0; offset--) {
    final day = today.subtract(Duration(days: offset));
    final reference = offset == 0
        ? now
        : DateTime(day.year, day.month, day.day, 23, 59, 59, 999, 999);
    daily.add((
      day: day,
      fatigue: muscleFatigue(
        sets: validSets.where((set) => !set.endedAt.isAfter(reference)),
        now: reference,
      ),
    ));
  }

  if (daily.every((entry) => entry.fatigue.isEmpty)) return const [];
  if (muscle != null &&
      daily.every((entry) => !entry.fatigue.containsKey(muscle))) {
    return const [];
  }

  final points = <FatigueTrendPoint>[];
  for (final entry in daily) {
    var value = muscle == null
        ? kRecoveredValue
        : entry.fatigue[muscle] ?? kRecoveredValue;
    if (muscle == null) {
      for (final fatigue in entry.fatigue.values) {
        if (fatigue > value) value = fatigue;
      }
    }
    points.add((day: entry.day, value: value));
  }
  return points;
}

/// Ventana de 14 días para la tendencia de fatiga (RF-9).
const int kFatigueTrendDays = 14;
