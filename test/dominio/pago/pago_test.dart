import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 31, 15, 30);

PagoEfectivo _efectivo({required int monto, required int entregado}) => PagoEfectivo(
      id: 'p-efectivo',
      monto: Colones.de(monto),
      fechaHora: _ahora,
      efectivoEntregado: Colones.de(entregado),
    );

PagoElectronico _electronico({
  required int monto,
  CanalElectronico canal = CanalElectronico.sinpe,
  String? referencia,
}) =>
    PagoElectronico(
      id: 'p-electronico',
      monto: Colones.de(monto),
      fechaHora: _ahora,
      canal: canal,
      referencia: referencia,
    );

void main() {
  group('Pago — lo que no se puede construir', () {
    test('un pago en efectivo con menos de lo que aporta no se construye', () {
      expect(
        () => _efectivo(monto: 24000, entregado: 20000),
        throwsA(isA<PagoInvalido>()),
      );
    });

    test('el motivo dice cuánto se aportaba y cuánto se entregó', () {
      expect(
        () => _efectivo(monto: 24000, entregado: 20000),
        throwsA(
          isA<PagoInvalido>().having(
            (PagoInvalido e) => e.motivo,
            'motivo',
            allOf(contains('24 000'), contains('20 000')),
          ),
        ),
      );
    });

    test('un pago de cero no se construye, sea del medio que sea', () {
      expect(() => _efectivo(monto: 0, entregado: 0), throwsA(isA<PagoInvalido>()));
      expect(() => _electronico(monto: 0), throwsA(isA<PagoInvalido>()));
    });

    test('ni lo que se paga ni lo que se entrega pasa del tope, sea del medio que sea', () {
      expect(_electronico(monto: Colones.tope).monto.monto, Colones.tope);
      expect(_efectivo(monto: 1, entregado: Colones.tope).vuelto.monto, Colones.tope - 1);
      for (final Pago Function() pago in <Pago Function()>[
        () => _electronico(monto: Colones.tope + 1),
        () => _efectivo(monto: Colones.tope + 1, entregado: Colones.tope + 1),
        () => _efectivo(monto: 1, entregado: Colones.tope + 1),
      ]) {
        expect(
          pago,
          throwsA(isA<PagoInvalido>()
              .having((PagoInvalido e) => e.motivo, 'motivo', Colones.motivoDelTope)),
        );
      }
    });

    test('la excepción se identifica y arrastra su motivo', () {
      const PagoInvalido fallo = PagoInvalido('El efectivo no alcanza');

      expect(fallo.toString(), 'PagoInvalido: El efectivo no alcanza');
    });
  });

  group('Pago — el vuelto', () {
    test('un pago electrónico nunca tiene vuelto', () {
      expect(_electronico(monto: 30000).vuelto, Colones.cero);
      expect(
        _electronico(monto: 30000, canal: CanalElectronico.transferencia).vuelto,
        Colones.cero,
      );
    });

    test('pagar justo en efectivo no deja vuelto', () {
      expect(_efectivo(monto: 24000, entregado: 24000).vuelto, Colones.cero);
    });

    test('el excedente en efectivo es el vuelto', () {
      expect(_efectivo(monto: 24000, entregado: 25000).vuelto, Colones.de(1000));
    });

    test('el ejemplo de la tabla de decisión: ₡54 000, ₡30 000 por SINPE, entrega ₡25 000', () {
      final Pago porSinpe = _electronico(monto: 30000);
      final Pago enEfectivo = _efectivo(monto: 24000, entregado: 25000);

      expect(porSinpe.monto + enEfectivo.monto, Colones.de(54000));
      expect(enEfectivo.vuelto, Colones.de(1000));
      expect(enEfectivo.vuelto, isNot(Colones.de(25000)));
    });

    test('restar contra el total en vez de contra la porción no pasa desapercibido', () {
      expect(() => Colones.de(25000) - Colones.de(54000), throwsA(isA<ImporteNegativo>()));
    });
  });

  group('Pago — la forma, que es por donde el cierre agrupa', () {
    test('cada medio tiene su forma, con clave estable y etiqueta legible', () {
      expect(_efectivo(monto: 100, entregado: 100).forma, FormaDePago.efectivo);
      expect(_electronico(monto: 100).forma, FormaDePago.sinpe);
      expect(
        _electronico(monto: 100, canal: CanalElectronico.transferencia).forma,
        FormaDePago.transferencia,
      );
    });

    test('las claves son las tres que el esquema guarda', () {
      expect(
        FormaDePago.values.map((FormaDePago f) => f.clave),
        <String>['EFECTIVO', 'SINPE', 'TRANSFERENCIA'],
      );
    });

    test('una clave desconocida lanza nombrándola', () {
      expect(
        () => FormaDePago.desdeClave('CRIPTO'),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.toString(),
            'menciona la clave',
            contains('CRIPTO'),
          ),
        ),
      );
    });

    test('ida y vuelta por la clave', () {
      for (final FormaDePago forma in FormaDePago.values) {
        expect(FormaDePago.desdeClave(forma.clave), forma);
      }
    });
  });

  group('Pago — lo demás del tipo', () {
    test('la referencia del pago electrónico es opcional', () {
      expect(_electronico(monto: 100).referencia, isNull);
      expect(_electronico(monto: 100, referencia: '9876').referencia, '9876');
    });

    test('el instante se conserva tal cual', () {
      expect(_efectivo(monto: 100, entregado: 100).fechaHora, _ahora);
    });
  });
}
