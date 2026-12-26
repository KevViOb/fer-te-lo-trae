import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DiaContable _elDia = DiaContable.deTexto('2026-09-06');

void main() {
  group('CierreCaja — lo que lleva', () {
    test('el día, cuántas facturas, lo vendido y lo recibido', () {
      final CierreCaja c = CierreCaja(
        dia: _elDia,
        facturas: 7,
        vendido: Colones.de(450000),
        recibido: Colones.de(300000),
      );

      expect(c.dia.texto, '2026-09-06');
      expect(c.facturas, 7);
      expect(c.vendido, Colones.de(450000));
      expect(c.recibido, Colones.de(300000));
    });

    test('recibido puede ser MENOR que vendido, y eso es el fiado', () {
      final CierreCaja c = CierreCaja(
        dia: _elDia,
        facturas: 1,
        vendido: Colones.de(45000),
        recibido: Colones.cero,
      );

      expect(c.recibido.monto, lessThan(c.vendido.monto));
    });

    test('recibido puede ser MAYOR que vendido, y eso es un abono viejo', () {
      final CierreCaja c = CierreCaja(
        dia: _elDia,
        facturas: 0,
        vendido: Colones.cero,
        recibido: Colones.de(80000),
      );

      expect(c.recibido.monto, greaterThan(c.vendido.monto));
    });
  });

  group('CierreCaja.enCero — el requisito y el criterio de aceptación', () {
    test('un día sin nada es un cierre con los tres en cero, no una ausencia', () {
      final CierreCaja c = CierreCaja.enCero(_elDia);

      expect(c.facturas, 0);
      expect(c.vendido, Colones.cero);
      expect(c.recibido, Colones.cero);
      expect(c.dia.texto, '2026-09-06', reason: 'Un cierre en cero sigue siendo el de un día.');
    });
  });

  group('CierreCaja — lo que NO lleva', () {
    test('no expone un campo con lo que falta cobrar', () {
      final String fuente =
          File('lib/nucleo/dominio/caja/cierre_de_caja.dart').readAsStringSync();

      for (final String prohibido in <String>['pendiente', 'porCobrar', 'fiado']) {
        expect(
          RegExp('Colones get $prohibido|final Colones $prohibido').hasMatch(fuente),
          isFalse,
          reason: 'CierreCaja ganó un campo derivado «$prohibido». Lo que falta cobrar es '
              '`vendido - recibido`, y guardarlo aparte crea un segundo lugar donde la misma '
              'verdad puede discrepar.',
        );
      }
    });
  });
}
