import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final Periodo _septiembre = Periodo.mes(DiaContable.deTexto('2026-09-06'));

void main() {
  group('IngresosPorForma — las tres formas del requisito', () {
    test('lleva el monto de cada forma y el período que las trajo', () {
      final IngresosPorForma i = IngresosPorForma(
        periodo: _septiembre,
        montos: <FormaDePago, Colones>{
          FormaDePago.efectivo: Colones.de(45000),
          FormaDePago.sinpe: Colones.de(30000),
          FormaDePago.transferencia: Colones.de(15000),
        },
      );

      expect(i.periodo, _septiembre);
      expect(i.montoDe(FormaDePago.efectivo), Colones.de(45000));
      expect(i.montoDe(FormaDePago.sinpe), Colones.de(30000));
      expect(i.montoDe(FormaDePago.transferencia), Colones.de(15000));
    });

    test('una forma que el motor no devolvió aparece en CERO, no ausente', () {
      final IngresosPorForma i = IngresosPorForma(
        periodo: _septiembre,
        montos: <FormaDePago, Colones>{FormaDePago.efectivo: Colones.de(45000)},
      );

      expect(i.montoDe(FormaDePago.sinpe), Colones.cero);
      expect(i.montoDe(FormaDePago.transferencia), Colones.cero);
    });

    test('un período sin ningún ingreso da las tres en cero, con su período', () {
      final IngresosPorForma i = IngresosPorForma.enCero(_septiembre);

      expect(i.periodo, _septiembre);
      for (final FormaDePago f in FormaDePago.values) {
        expect(i.montoDe(f), Colones.cero, reason: 'la forma ${f.clave} no vino en cero');
      }
      expect(i.total, Colones.cero);
    });

    test('recorre el enum y no una lista escrita a mano', () {
      final IngresosPorForma i = IngresosPorForma.enCero(_septiembre);

      expect(i.formas, FormaDePago.values);
      expect(i.formas.length, FormaDePago.values.length);
    });
  });

  group('IngresosPorForma — el total, y que se calcula acá', () {
    test('el total es la suma de las tres', () {
      final IngresosPorForma i = IngresosPorForma(
        periodo: _septiembre,
        montos: <FormaDePago, Colones>{
          FormaDePago.efectivo: Colones.de(45000),
          FormaDePago.sinpe: Colones.de(30000),
          FormaDePago.transferencia: Colones.de(15000),
        },
      );

      expect(i.total, Colones.de(90000));
    });

    test('el total NO se recibe por parámetro: se calcula', () {
      final IngresosPorForma i = IngresosPorForma(
        periodo: _septiembre,
        montos: <FormaDePago, Colones>{FormaDePago.sinpe: Colones.de(7000)},
      );

      expect(i.total, Colones.de(7000));
    });

    test('las formas que faltan no rompen la suma', () {
      final IngresosPorForma i = IngresosPorForma(
        periodo: _septiembre,
        montos: <FormaDePago, Colones>{FormaDePago.transferencia: Colones.de(12000)},
      );

      expect(i.total, Colones.de(12000));
    });
  });
}
