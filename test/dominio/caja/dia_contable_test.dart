import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';

void main() {
  group('DiaContable — el corte de las 22:00', () {
    test('una venta de la mañana cae en su propio día', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 8, 24, 9, 30));

      expect(dia.texto, '2026-08-24');
    });

    test('una venta de las 21:59 todavía es del mismo día', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 8, 24, 21, 59, 59));

      expect(dia.texto, '2026-08-24');
    });

    test('las 22:00 en punto ya son del día siguiente', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 8, 24, 22));

      expect(dia.texto, '2026-08-25');
    });

    test('las 22:01 son del día siguiente', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 8, 24, 22, 1));

      expect(dia.texto, '2026-08-25');
    });

    test('una venta registrada a las 22:30 pertenece al día siguiente', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 8, 24, 22, 30));

      expect(dia.texto, '2026-08-25');
    });

    test('la medianoche pertenece al día del calendario que empieza', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 8, 25, 0, 15));

      expect(dia.texto, '2026-08-25');
    });
  });

  group('DiaContable — los bordes del calendario', () {
    test('el último día del mes pasa al primero del siguiente', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 8, 31, 22, 30));

      expect(dia.texto, '2026-09-01');
    });

    test('el 31 de diciembre pasa al año siguiente', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 12, 31, 23, 45));

      expect(dia.texto, '2027-01-01');
      expect(dia.anio, 2027);
      expect(dia.mes, 1);
      expect(dia.dia, 1);
    });

    test('el 28 de febrero de un año bisiesto pasa al 29', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2028, 2, 28, 22, 30));

      expect(dia.texto, '2028-02-29');
    });

    test('el 28 de febrero de un año no bisiesto pasa al 1 de marzo', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 2, 28, 22, 30));

      expect(dia.texto, '2026-03-01');
    });
  });

  group('DiaContable — ida y vuelta por la persistencia', () {
    test('lo que se guarda es lo que vuelve', () {
      final DiaContable original = DiaContable.deEmision(DateTime(2026, 8, 24, 22, 30));
      final DiaContable recuperado = DiaContable.deTexto(original.texto);

      expect(recuperado, original);
      expect(recuperado.hashCode, original.hashCode);
    });

    test('el texto lleva ceros a la izquierda, para que ordene', () {
      final DiaContable dia = DiaContable.deEmision(DateTime(2026, 1, 5, 10));

      expect(dia.texto, '2026-01-05');
    });

    test('el orden lexicográfico del texto es el orden cronológico', () {
      final List<String> dias = <String>[
        DiaContable.deEmision(DateTime(2026, 12, 1, 10)).texto,
        DiaContable.deEmision(DateTime(2026, 1, 5, 10)).texto,
        DiaContable.deEmision(DateTime(2026, 2, 28, 10)).texto,
      ]..sort();

      expect(dias, <String>['2026-01-05', '2026-02-28', '2026-12-01']);
    });

    test('un texto que no es una fecha no se acepta', () {
      expect(() => DiaContable.deTexto(''), throwsA(isA<DiaContableInvalido>()));
      expect(() => DiaContable.deTexto('24-08-2026'), throwsA(isA<DiaContableInvalido>()));
      expect(() => DiaContable.deTexto('2026-13-01'), throwsA(isA<DiaContableInvalido>()));
      expect(() => DiaContable.deTexto('2026-02-30'), throwsA(isA<DiaContableInvalido>()));
    });
  });

  group('DiaContable — no es un instante, y por eso no pasa por MarcaDeTiempo', () {
    test('dos emisiones del mismo día a horas distintas dan el mismo día contable', () {
      final DiaContable manana = DiaContable.deEmision(DateTime(2026, 8, 24, 8));
      final DiaContable tarde = DiaContable.deEmision(DateTime(2026, 8, 24, 17, 45));

      expect(manana, tarde);
    });

    test('el mismo momento en UTC y en local da el mismo día contable', () {
      final DateTime local = DateTime(2026, 8, 24, 15, 30);
      final DiaContable desdeLocal = DiaContable.deEmision(local);
      final DiaContable desdeUtc = DiaContable.deEmision(
        DateTime.utc(2026, 8, 24, 15, 30),
      );

      expect(desdeUtc, desdeLocal);
    });
  });
}
