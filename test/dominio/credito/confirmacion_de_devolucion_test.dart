import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_devolucion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

void main() {
  group('ConfirmacionDeDevolucion', () {
    test('cubre lo abonado que se mostró, aunque llegue como otra instancia', () {
      final ConfirmacionDeDevolucion confirmacion = ConfirmacionDeDevolucion(Colones.de(20000));

      expect(confirmacion.abonadoConfirmado, Colones.de(20000));
      expect(confirmacion.cubre(Colones.de(20000)), isTrue);
    });

    test('lo abonado que SUBIÓ entre el aviso y la anulación no queda cubierto', () {
      final ConfirmacionDeDevolucion confirmacion = ConfirmacionDeDevolucion(Colones.de(20000));

      expect(
        confirmacion.cubre(Colones.de(25000)),
        isFalse,
        reason: 'Entró un abono de ₡5 000 después del aviso: lo que Rafael vio ya no es lo que '
            'queda por devolver, así que hay que volver a preguntar.',
      );
    });

    test('lo abonado que BAJÓ tampoco queda cubierto: la comparación es exacta', () {
      final ConfirmacionDeDevolucion confirmacion = ConfirmacionDeDevolucion(Colones.de(20000));

      expect(
        confirmacion.cubre(Colones.de(15000)),
        isFalse,
        reason: 'Un «al menos» escondería que el número cambió, que es el criterio del caso borde de '
            'la historia y de `ConfirmacionDeFiado.cubre`.',
      );
    });

    test('una confirmación de cero no cubre abonos reales', () {
      const ConfirmacionDeDevolucion confirmacion = ConfirmacionDeDevolucion(Colones.cero);

      expect(confirmacion.cubre(Colones.de(1)), isFalse);
    });
  });
}
