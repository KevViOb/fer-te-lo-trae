import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

void main() {
  group('MotivoDeAnulacion', () {
    test('recorta los espacios de las puntas y no los de adentro', () {
      expect(MotivoDeAnulacion('  Se registró  dos veces  ').texto, 'Se registró  dos veces');
    });

    test('vacío, solo espacios o solo saltos de línea no se construyen', () {
      expect(() => MotivoDeAnulacion(''), throwsA(isA<MotivoDeAnulacionVacio>()));
      expect(() => MotivoDeAnulacion('   '), throwsA(isA<MotivoDeAnulacionVacio>()));
      expect(() => MotivoDeAnulacion('\t\n '), throwsA(isA<MotivoDeAnulacionVacio>()));
    });
  });

  group('Anulacion', () {
    test('conserva lo que recibe, sin cruzar los identificadores', () {
      final MotivoDeAnulacion motivo = MotivoDeAnulacion('Devolvió la mercadería');
      final DateTime momento = DateTime.utc(2026, 9, 13, 16, 45);

      final Anulacion anulacion = Anulacion(
        id: 'an-1',
        facturaId: 'f-7',
        usuarioId: 'u-rafael',
        motivo: motivo,
        fechaHora: momento,
        montoPorDevolver: null,
      );

      expect(anulacion.id, 'an-1');
      expect(anulacion.facturaId, 'f-7');
      expect(anulacion.usuarioId, 'u-rafael');
      expect(anulacion.motivo, same(motivo));
      expect(anulacion.fechaHora, momento);
    });
  });

  group('Anulacion.montoPorDevolver — sus tres formas', () {
    Anulacion conMonto(Colones? monto) => Anulacion(
          id: 'an-1',
          facturaId: 'f-7',
          usuarioId: 'u-rafael',
          motivo: MotivoDeAnulacion('Devolvió la mercadería'),
          fechaHora: DateTime.utc(2026, 9, 14, 10),
          montoPorDevolver: monto,
        );

    test('R2 · sin cuenta por cobrar es nulo, no cero', () {
      expect(conMonto(null).montoPorDevolver, isNull);
    });

    test('R3 · con cuenta y sin abonos es cero, no nulo', () {
      expect(conMonto(Colones.cero).montoPorDevolver, Colones.cero);
    });

    test('R4 · con abonos es lo abonado', () {
      expect(conMonto(Colones.de(18000)).montoPorDevolver, Colones.de(18000));
    });
  });
}
