import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';

/// Un jueves a las 15:30, en UTC.
final DateTime _ahora = DateTime.utc(2026, 9, 3, 15, 30);

void main() {
  group('por omisión son tres días', () {
    test('propone exactamente tres días después, conservando la hora', () {
      final Vencimiento propuesto = Vencimiento.porOmision(_ahora);

      expect(propuesto.cuando, DateTime.utc(2026, 9, 6, 15, 30));
    });

    test('el tres es una constante con nombre y no un literal suelto', () {
      expect(Vencimiento.diasPorOmision, 3);

      expect(
        Vencimiento.porOmision(_ahora).cuando.difference(_ahora).inDays,
        Vencimiento.diasPorOmision,
      );
    });

    test('cruzar el fin de mes no descuadra la cuenta', () {
      final Vencimiento propuesto = Vencimiento.porOmision(DateTime.utc(2026, 9, 29, 8));

      expect(propuesto.cuando, DateTime.utc(2026, 10, 2, 8));
    });
  });

  group('una fecha que ya pasó se rechaza', () {
    test('un vencimiento anterior al momento actual no se puede construir', () {
      expect(
        () => Vencimiento.el(_ahora.subtract(const Duration(minutes: 1)), desde: _ahora),
        throwsA(isA<VencimientoEnElPasado>()),
      );
    });

    test('el rechazo dice cuál era la fecha, no solo que está mal', () {
      expect(
        () => Vencimiento.el(DateTime.utc(2026, 9, 1), desde: _ahora),
        throwsA(
          isA<VencimientoEnElPasado>().having(
            (VencimientoEnElPasado e) => e.motivo,
            'motivo',
            contains('2026'),
          ),
        ),
      );
    });

    test('el mismo instante tampoco sirve: una cotización que nace vencida no vale nada', () {
      expect(
        () => Vencimiento.el(_ahora, desde: _ahora),
        throwsA(isA<VencimientoEnElPasado>()),
      );
    });

    test('un minuto después sí se puede: el usuario elige la hora', () {
      final Vencimiento elegido =
          Vencimiento.el(_ahora.add(const Duration(minutes: 1)), desde: _ahora);

      expect(elegido.cuando, _ahora.add(const Duration(minutes: 1)));
    });
  });

  group('lo que ya estaba guardado vuelve sin validarse', () {
    test('un vencimiento del año pasado se reconstruye sin lanzar', () {
      final Vencimiento viejo = Vencimiento.leido(DateTime.utc(2025, 3, 1));

      expect(viejo.cuando, DateTime.utc(2025, 3, 1));
      expect(viejo.vencidoA(_ahora), isTrue);
    });

    test('y la puerta que sí valida sigue rechazándolo', () {
      expect(
        () => Vencimiento.el(DateTime.utc(2025, 3, 1), desde: _ahora),
        throwsA(isA<VencimientoEnElPasado>()),
      );
    });
  });

  group('desde cuándo está vencida', () {
    final Vencimiento vence = Vencimiento.el(DateTime.utc(2026, 9, 6, 15, 30), desde: _ahora);

    test('antes de la fecha, no está vencida', () {
      expect(vence.vencidoA(DateTime.utc(2026, 9, 6, 15, 29)), isFalse);
    });

    test('en el instante exacto todavía vale', () {
      expect(vence.vencidoA(DateTime.utc(2026, 9, 6, 15, 30)), isFalse);
    });

    test('un milisegundo después, ya venció', () {
      expect(
        vence.vencidoA(DateTime.utc(2026, 9, 6, 15, 30, 0, 1)),
        isTrue,
      );
    });

    test('días después sigue vencida', () {
      expect(vence.vencidoA(DateTime.utc(2026, 10, 1)), isTrue);
    });
  });
}
