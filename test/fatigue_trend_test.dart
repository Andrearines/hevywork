import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/domain/fatigue_trend.dart'
    show fatigueTrend, kFatigueTrendDays;
import 'package:hevywork/domain/muscle_fatigue.dart';

void main() {
  final now = DateTime(2026, 10, 27, 18);

  FatigueSet set({
    DateTime? endedAt,
    String setType = 'normal',
    double weightKg = 50,
    int reps = 10,
    String target = 'quads',
    List<String> secondaryMuscles = const [],
  }) => (
    endedAt: endedAt ?? now,
    volume: weightKg * reps,
    setType: setType,
    target: target,
    secondaryMuscles: secondaryMuscles,
  );

  test('sin datos devuelve lista vacía', () {
    expect(
      fatigueTrend(sets: const [], days: kFatigueTrendDays, now: now),
      isEmpty,
    );
  });

  test('un punto por día en la ventana de 14 días, hoy el último', () {
    final points = fatigueTrend(
      sets: [set()],
      days: kFatigueTrendDays,
      now: now,
    );

    expect(points, hasLength(kFatigueTrendDays));
    expect(points.last.day, DateTime(2026, 10, 27));
    expect(points.first.day, DateTime(2026, 10, 14));
    expect(points.last.value, kHighValue);
    expect(points.first.value, kRecoveredValue);
  });

  test('los valores viven en el rango 0–1 y hoy refleja las series de hoy', () {
    final points = fatigueTrend(
      sets: [set(), set(weightKg: 30, reps: 8), set(weightKg: 20, reps: 5)],
      days: kFatigueTrendDays,
      now: now,
    );

    expect(points, hasLength(kFatigueTrendDays));
    for (final point in points) {
      expect(point.value, inInclusiveRange(0, 1));
    }
    expect(points.last.value, kHighValue);
  });

  test('con músculo concreto solo puntúa ese músculo', () {
    final sets = [set(), set(target: 'pectorals')];

    final quads = fatigueTrend(
      sets: sets,
      days: kFatigueTrendDays,
      now: now,
      muscle: 'quadriceps',
    );
    final unrelated = fatigueTrend(
      sets: sets,
      days: kFatigueTrendDays,
      now: now,
      muscle: 'biceps',
    );
    final global = fatigueTrend(sets: sets, days: kFatigueTrendDays, now: now);

    expect(quads, hasLength(kFatigueTrendDays));
    expect(quads.last.value, kHighValue);
    expect(unrelated, isEmpty);
    expect(global, hasLength(kFatigueTrendDays));
    expect(global.last.value, kHighValue);
  });

  test('un músculo sin series en la ventana devuelve lista vacía', () {
    final points = fatigueTrend(
      sets: [set()],
      days: kFatigueTrendDays,
      now: now,
      muscle: 'forearms',
    );

    expect(points, isEmpty);
  });

  test('las series futuras no alimentan la tendencia', () {
    final futureOnly = fatigueTrend(
      sets: [set(endedAt: now.add(const Duration(days: 1)))],
      days: kFatigueTrendDays,
      now: now,
    );
    final withPresent = fatigueTrend(
      sets: [
        set(endedAt: now.add(const Duration(days: 1))),
        set(),
      ],
      days: kFatigueTrendDays,
      now: now,
    );

    expect(futureOnly, isEmpty);
    expect(withPresent, hasLength(kFatigueTrendDays));
    expect(withPresent.last.day, DateTime(2026, 10, 27));
    expect(withPresent.last.value, kHighValue);
  });

  test('la ventana personalizada respeta los días pedidos', () {
    final points = fatigueTrend(sets: [set()], days: 3, now: now);

    expect(points, hasLength(3));
    expect(points.first.day, DateTime(2026, 10, 25));
    expect(points.last.day, DateTime(2026, 10, 27));
  });

  test('una serie secundaria alimenta su músculo y el pico global', () {
    final sets = [
      set(target: 'pectorals', secondaryMuscles: ['forearms']),
    ];

    final secondary = fatigueTrend(
      sets: sets,
      days: kFatigueTrendDays,
      now: now,
      muscle: 'forearms',
    );
    final global = fatigueTrend(sets: sets, days: kFatigueTrendDays, now: now);

    expect(secondary, hasLength(kFatigueTrendDays));
    expect(secondary.last.value, kOptimalValue);
    expect(global.last.value, kHighValue);
  });

  test('la tendencia reproduce la recuperación del dominio por día', () {
    final points = fatigueTrend(
      sets: [set(endedAt: now.subtract(const Duration(days: 2)))],
      days: kFatigueTrendDays,
      now: now,
    );

    expect(points[11].value, kHighValue);
    expect(points[12].value, kHighValue);
    expect(points[13].value, kOptimalValue);
    expect(points.first.value, kRecoveredValue);
  });

  test('cardio no inventa tendencia pero sus secundarios sí aportan', () {
    final withoutZone = fatigueTrend(
      sets: [set(target: 'cardiovascular system')],
      days: kFatigueTrendDays,
      now: now,
    );
    final withSecondary = fatigueTrend(
      sets: [
        set(target: 'cardiovascular system', secondaryMuscles: ['biceps']),
      ],
      days: kFatigueTrendDays,
      now: now,
    );

    expect(withoutZone, isEmpty);
    expect(withSecondary.last.value, kOptimalValue);
  });

  test('warmup no aporta y peso corporal conserva el rol muscular', () {
    final warmup = fatigueTrend(
      sets: [set(setType: 'warmup')],
      days: kFatigueTrendDays,
      now: now,
    );
    final bodyweight = fatigueTrend(
      sets: [set(weightKg: 0)],
      days: kFatigueTrendDays,
      now: now,
    );

    expect(warmup, isEmpty);
    expect(bodyweight.last.value, kHighValue);
  });
}
