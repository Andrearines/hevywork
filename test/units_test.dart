import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/domain/units.dart';
import 'package:hevywork/domain/weight_progress.dart';

void main() {
  group('weightUnitOf / lengthUnitOf (RF-4)', () {
    test('métrico usa kg y cm', () {
      expect(weightUnitOf('metric'), 'kg');
      expect(lengthUnitOf('metric'), 'cm');
    });

    test('imperial usa lb y in', () {
      expect(weightUnitOf('imperial'), 'lb');
      expect(lengthUnitOf('imperial'), 'in');
    });
  });

  group('conversión de peso (kg ↔ lb)', () {
    test('displayWeightKg convierte a lb en imperial y pasa en métrico', () {
      expect(displayWeightKg(80, 'imperial'), closeTo(176.37, 0.01));
      expect(displayWeightKg(80, 'metric'), 80);
    });

    test('toKg devuelve siempre a la base kg', () {
      expect(
        toKg(displayWeightKg(80, 'imperial'), 'imperial'),
        closeTo(80, 1e-9),
      );
      expect(toKg(100, 'metric'), 100);
    });

    test('un kilogramo pesa 2,2046 lb', () {
      expect(displayWeightKg(1, 'imperial'), closeTo(2.2046, 0.001));
    });
  });

  group('conversión de longitud (cm ↔ in)', () {
    test('displayLengthCm convierte a pulgadas en imperial', () {
      expect(displayLengthCm(25.4, 'imperial'), closeTo(10, 1e-9));
      expect(displayLengthCm(100, 'metric'), 100);
    });

    test('toCm devuelve siempre a la base cm', () {
      expect(toCm(10, 'imperial'), closeTo(25.4, 1e-9));
      expect(toCm(10, 'metric'), 10);
    });
  });

  group('formateadores', () {
    test(
      'formatDisplay: entero sin decimales, el resto con máximo dos decimales',
      () {
        expect(formatDisplay(80), '80');
        expect(formatDisplay(78.4), '78.40');
        expect(formatDisplay(176.369809744), '176.37');
        expect(formatDisplay(9.999999999999998), '10');
      },
    );

    test('formatWeightKg y formatLengthCm presentan en la unidad', () {
      expect(formatWeightKg(80, 'metric'), '80');
      expect(formatWeightKg(80, 'imperial'), '176.37');
      expect(formatLengthCm(25.4, 'metric'), '25.40');
      expect(formatLengthCm(25.4, 'imperial'), '10');
      expect(formatLengthCm(100, 'imperial'), '39.37');
    });
  });

  group('precisión numérica (021/T-002, CA-13/CA-14)', () {
    test('40 exacto y ruido binario se presentan sin 39.99', () {
      expect(formatWeightKg(40, 'metric'), '40');
      expect(formatDisplay(39.99999999999999), '40');
      expect(formatDisplay(80.50000000000001), '80.50');
      expect(formatDisplay(12000.0), '12000');
      expect(formatDisplay(1.25), '1.25');
      expect(formatDisplay(61.25), '61.25');
      expect(
        toKg(displayWeightKg(40, 'imperial'), 'imperial'),
        closeTo(40, 1e-9),
      );
    });

    test('40 kg equivalen a 88.18 lb', () {
      expect(formatWeightKg(40, 'imperial'), '88.18');
    });

    test('100 lb persisten como 45.359 kg y vuelven a 100 lb sin deriva', () {
      final kg = toKg(100, 'imperial');
      expect(kg, closeTo(45.359237, 1e-6));
      expect(displayWeightKg(kg, 'imperial'), closeTo(100, 1e-9));
      expect(formatWeightKg(kg, 'imperial'), '100');
    });
  });

  group('pasos de edición', () {
    test('1,25 kg en métrico y 2,5 lb en imperial', () {
      expect(weightStepOf('metric'), 1.25);
      expect(weightStepOf('imperial'), 2.5);
    });

    test('1 cm en métrico y 0,5 in en imperial', () {
      expect(lengthStepOf('metric'), 1);
      expect(lengthStepOf('imperial'), 0.5);
    });
  });

  group('kgDeltaLabel con unidad (RF-4)', () {
    test('por defecto sigue en kg', () {
      expect(kgDeltaLabel(-1.2), '-1.20 kg');
      expect(kgDeltaLabel(0.4), '+0.40 kg');
      expect(kgDeltaLabel(1.25), '+1.25 kg');
    });

    test('en imperial presenta lb equivalente', () {
      expect(kgDeltaLabel(-1, unitSystem: 'imperial'), '-2.20 lb');
      expect(kgDeltaLabel(1, unitSystem: 'imperial'), '+2.20 lb');
    });
  });
}
