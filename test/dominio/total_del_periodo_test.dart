import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final Periodo _septiembre = Periodo.mes(DiaContable.deTexto('2026-09-06'));

void main() {
  group('TotalDelPeriodo — los TRES números del requisito', () {
    test('el período, cuántas facturas, lo vendido y lo recibido', () {
      final TotalDelPeriodo t = TotalDelPeriodo(
        periodo: _septiembre,
        facturas: 7,
        vendido: Colones.de(450000),
        recibido: Colones.de(300000),
      );

      expect(t.periodo, _septiembre);
      expect(t.facturas, 7);
      expect(t.vendido, Colones.de(450000));
      expect(t.recibido, Colones.de(300000));
    });

    test('lleva el período entero y no un texto: el caso borde pide nombrarlo', () {
      final TotalDelPeriodo t = TotalDelPeriodo.enCero(_septiembre);

      expect(t.periodo.granularidad, Granularidad.mes);
      expect(t.periodo.desde.texto, '2026-09-01');
      expect(t.periodo.hasta.texto, '2026-09-30');
    });

    test('recibido puede ser MENOR que vendido, y eso es el fiado', () {
      final TotalDelPeriodo t = TotalDelPeriodo(
        periodo: _septiembre,
        facturas: 1,
        vendido: Colones.de(45000),
        recibido: Colones.cero,
      );

      expect(t.recibido.monto, lessThan(t.vendido.monto));
    });

    test('recibido puede ser MAYOR que vendido, y eso son abonos de otro período', () {
      final TotalDelPeriodo t = TotalDelPeriodo(
        periodo: _septiembre,
        facturas: 0,
        vendido: Colones.cero,
        recibido: Colones.de(80000),
      );

      expect(t.recibido.monto, greaterThan(t.vendido.monto));
    });
  });

  group('TotalDelPeriodo.enCero — el caso borde y el criterio de aceptación', () {
    test('un período sin nada es un total en cero, no una ausencia', () {
      final TotalDelPeriodo t = TotalDelPeriodo.enCero(_septiembre);

      expect(t.facturas, 0);
      expect(t.vendido, Colones.cero);
      expect(t.recibido, Colones.cero);
      expect(t.periodo, _septiembre, reason: 'Un total en cero sigue siendo el de un período.');
    });

    test('es lo que hace posible el criterio de aceptación: un mes vacío de la serie sale en cero', () {
      final List<TotalDelPeriodo> serie = <TotalDelPeriodo>[
        for (int mes = 1; mes <= 12; mes++)
          TotalDelPeriodo.enCero(Periodo.mes(DiaContable.deTexto('2026-${'$mes'.padLeft(2, '0')}-01'))),
      ];

      expect(serie, hasLength(12));
      expect(serie.first.periodo.desde.texto, '2026-01-01');
      expect(serie.last.periodo.hasta.texto, '2026-12-31');
      expect(serie.every((TotalDelPeriodo t) => t.facturas == 0), isTrue);
    });
  });

  group('TotalDelPeriodo — lo que NO lleva', () {
    test('no expone un campo con lo que falta cobrar', () {
      final String fuente =
          File('lib/nucleo/dominio/caja/total_del_periodo.dart').readAsStringSync();

      for (final String prohibido in <String>['pendiente', 'porCobrar', 'fiado']) {
        expect(
          RegExp('Colones get $prohibido|final Colones $prohibido').hasMatch(fuente),
          isFalse,
          reason: '`$prohibido` es `vendido - recibido`. Un tercer campo derivado es un segundo '
              'lugar donde la misma verdad puede discrepar.',
        );
      }
    });

    test('NO es CierreCaja: coinciden en la forma, no en qué son', () {
      final String fuente =
          File('lib/nucleo/dominio/caja/total_del_periodo.dart').readAsStringSync();

      expect(
        fuente.contains('extends CierreCaja') || fuente.contains('implements CierreCaja'),
        isFalse,
        reason: 'El total de un período no es un cierre de caja. Atarlos haría que el día y el '
            'mes tuvieran que responder lo mismo para siempre.',
      );
    });
  });
}
