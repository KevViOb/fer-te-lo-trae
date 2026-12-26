import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_fiado.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

void main() {
  group('ConfirmacionDeFiado', () {
    test('cubre el saldo que se mostró', () {
      const ConfirmacionDeFiado confirmacion = ConfirmacionDeFiado(Colones.cero);

      expect(
        const ConfirmacionDeFiado(Colones.cero).saldoConfirmado,
        Colones.cero,
        reason: 'La confirmación guarda el saldo que se le mostró a quien confirmó.',
      );
      expect(confirmacion.cubre(Colones.cero), isTrue);
    });

    test('el mismo saldo, construido aparte, también queda cubierto', () {
      final ConfirmacionDeFiado confirmacion = ConfirmacionDeFiado(Colones.de(12500));

      expect(confirmacion.cubre(Colones.de(12500)), isTrue);
    });

    test('un saldo que SUBIÓ entre el aviso y la emisión no queda cubierto', () {
      final ConfirmacionDeFiado confirmacion = ConfirmacionDeFiado(Colones.de(30000));

      expect(
        confirmacion.cubre(Colones.de(45000)),
        isFalse,
        reason: 'Rafael confirmó sobre ₡30 000 y la deuda real es ₡45 000: el número que miró '
            'para decidir ya no es el que hay, así que hay que volver a preguntar.',
      );
    });

    test('un saldo que BAJÓ tampoco queda cubierto, y esa mitad importa igual', () {
      final ConfirmacionDeFiado confirmacion = ConfirmacionDeFiado(Colones.de(30000));

      expect(
        confirmacion.cubre(Colones.de(10000)),
        isFalse,
        reason: 'La comparación es exacta y no «al menos». Un saldo menor tampoco es el que se '
            'mostró, y aceptar la confirmación escondería que la deuda cambió — que es el mismo '
            'criterio con que `ConfirmacionDeDescuentos.cubre` compara exactamente.',
      );
    });

    test('una confirmación de cero no cubre una deuda real', () {
      const ConfirmacionDeFiado confirmacion = ConfirmacionDeFiado(Colones.cero);

      expect(
        confirmacion.cubre(Colones.de(1)),
        isFalse,
        reason: 'Es el caso que convierte «no debía nada cuando miré» en un cheque en blanco.',
      );
    });
  });
}
