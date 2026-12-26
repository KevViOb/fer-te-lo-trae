import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';

DiaContable _dia(String texto) => DiaContable.deTexto(texto);

void main() {
  group('el día', () {
    test('empieza y termina en el mismo día', () {
      final Periodo p = Periodo.dia(_dia('2026-08-13'));

      expect(p.desde, _dia('2026-08-13'));
      expect(p.hasta, _dia('2026-08-13'));
      expect(p.granularidad, Granularidad.dia);
    });
  });

  group('la semana, de lunes a domingo', () {
    test('el jueves 13 de agosto de 2026 cae en la semana del 10 al 16', () {
      final Periodo p = Periodo.semana(_dia('2026-08-13'));

      expect(p.desde, _dia('2026-08-10'), reason: 'el lunes de esa semana');
      expect(p.hasta, _dia('2026-08-16'), reason: 'el domingo de esa semana');
    });

    test('el domingo 9 queda AFUERA — es de la semana anterior', () {
      final Periodo p = Periodo.semana(_dia('2026-08-13'));

      expect(p.desde.texto.compareTo('2026-08-09') > 0, isTrue,
          reason: 'Si la semana empezara el domingo, el 9 sería su primer día.');
    });

    test('el domingo 16 queda ADENTRO — es el último día', () {
      final Periodo p = Periodo.semana(_dia('2026-08-13'));

      expect(p.hasta, _dia('2026-08-16'),
          reason: 'Si la semana empezara el domingo, el 16 abriría la siguiente.');
    });

    test('pedir la semana desde su propio lunes da la misma semana', () {
      expect(Periodo.semana(_dia('2026-08-10')), Periodo.semana(_dia('2026-08-13')));
    });

    test('pedir la semana desde su propio domingo da la misma semana', () {
      expect(Periodo.semana(_dia('2026-08-16')), Periodo.semana(_dia('2026-08-13')));
    });

    test('una semana que cruza el fin de mes no se parte', () {
      final Periodo p = Periodo.semana(_dia('2026-09-02'));

      expect(p.desde, _dia('2026-08-31'), reason: 'el lunes cae en agosto');
      expect(p.hasta, _dia('2026-09-06'));
    });

    test('una semana que cruza el fin de año no se parte', () {
      final Periodo p = Periodo.semana(_dia('2026-01-01'));

      expect(p.desde, _dia('2025-12-29'));
      expect(p.hasta, _dia('2026-01-04'));
    });
  });

  group('el mes', () {
    test('va del primero al último', () {
      final Periodo p = Periodo.mes(_dia('2026-08-13'));

      expect(p.desde, _dia('2026-08-01'));
      expect(p.hasta, _dia('2026-08-31'));
    });

    test('un mes de treinta días termina el 30', () {
      expect(Periodo.mes(_dia('2026-09-15')).hasta, _dia('2026-09-30'));
    });

    test('febrero de un año común termina el 28', () {
      expect(Periodo.mes(_dia('2026-02-10')).hasta, _dia('2026-02-28'));
    });

    test('febrero de un año bisiesto termina el 29', () {
      expect(Periodo.mes(_dia('2028-02-10')).hasta, _dia('2028-02-29'));
    });

    test('diciembre no se pasa al año siguiente', () {
      final Periodo p = Periodo.mes(_dia('2026-12-05'));

      expect(p.desde, _dia('2026-12-01'));
      expect(p.hasta, _dia('2026-12-31'));
    });
  });

  group('el año', () {
    test('va del 1 de enero al 31 de diciembre', () {
      final Periodo p = Periodo.anio(_dia('2026-08-13'));

      expect(p.desde, _dia('2026-01-01'));
      expect(p.hasta, _dia('2026-12-31'));
    });

    test('el 31 de diciembre pertenece a su propio año', () {
      expect(Periodo.anio(_dia('2026-12-31')).hasta, _dia('2026-12-31'));
    });
  });

  group('el orden de los extremos', () {
    test('ningún camino público produce un período invertido', () {
      final List<DiaContable> dias = <DiaContable>[
        _dia('2026-01-01'),
        _dia('2026-03-01'),
        _dia('2026-08-13'),
        _dia('2026-12-31'),
        _dia('2028-02-29'),
      ];

      for (final DiaContable d in dias) {
        for (final Periodo p in <Periodo>[
          Periodo.dia(d),
          Periodo.semana(d),
          Periodo.mes(d),
          Periodo.anio(d),
        ]) {
          expect(p.desde.texto.compareTo(p.hasta.texto) <= 0, isTrue,
              reason: '$p tiene los extremos al revés.');
        }
      }
    });

    test('el día elegido siempre cae dentro de su propio período', () {
      final DiaContable d = _dia('2026-08-13');

      for (final Periodo p in <Periodo>[
        Periodo.dia(d),
        Periodo.semana(d),
        Periodo.mes(d),
        Periodo.anio(d),
      ]) {
        expect(d.texto.compareTo(p.desde.texto) >= 0, isTrue, reason: '$p empieza después');
        expect(d.texto.compareTo(p.hasta.texto) <= 0, isTrue, reason: '$p termina antes');
      }
    });
  });

  group('igualdad', () {
    test('dos períodos de la misma granularidad y los mismos extremos son iguales', () {
      expect(Periodo.mes(_dia('2026-08-01')), Periodo.mes(_dia('2026-08-31')));
    });
  });
}
