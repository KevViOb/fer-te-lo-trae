import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

void main() {
  group('el umbral está escrito una sola vez (requisito como precedente)', () {
    test('es cuarenta', () {
      expect(Descuento.umbralDeAlerta, 40);
    });
  });

  group('el borde, a los dos lados y en el medio', () {
    final Colones base = Colones.de(30000);

    test('39 % no lo supera', () {
      expect(DescuentoPorcentaje(39).superaUmbralSobre(base), isFalse);
    });

    test('exactamente 40 % NO lo supera', () {
      expect(DescuentoPorcentaje(40).superaUmbralSobre(base), isFalse);
    });

    test('41 % lo supera — el criterio literal del requisito', () {
      expect(DescuentoPorcentaje(41).superaUmbralSobre(base), isTrue);
    });
  });

  group('la comparación es exacta, no contra un 40 % redondeado', () {
    test('₡42 sobre una base de ₡104 —40,38 %— lo supera', () {
      expect(
        DescuentoMonto(42).superaUmbralSobre(Colones.de(104)),
        isTrue,
        reason: 'el 40 % redondeado de ₡104 es ₡42, así que la versión aproximada '
            'contestaría que no; el 40,38 % real sí supera el umbral',
      );
    });

    test('₡41 sobre esa misma base —39,42 %— no lo supera', () {
      expect(DescuentoMonto(41).superaUmbralSobre(Colones.de(104)), isFalse);
    });
  });

  group('un descuento en colones se mide igual', () {
    test('₡15 000 sobre ₡30 000 —50 %— lo supera', () {
      expect(DescuentoMonto(15000).superaUmbralSobre(Colones.de(30000)), isTrue);
    });

    test('₡12 000 sobre ₡30 000 —40 % exacto— no lo supera', () {
      expect(DescuentoMonto(12000).superaUmbralSobre(Colones.de(30000)), isFalse);
    });
  });

  group('el monto topado es el que se mide', () {
    test('₡8 000 sobre una línea de ₡5 000 lo supera', () {
      expect(DescuentoMonto(8000).superaUmbralSobre(Colones.de(5000)), isTrue);
    });

    test('y el monto medido es ₡5 000, no ₡8 000', () {
      expect(DescuentoMonto(8000).montoSobre(Colones.de(5000)), Colones.de(5000));
    });
  });

  group('los casos que no disparan', () {
    test('SinDescuento no supera nunca, sobre ninguna base', () {
      const SinDescuento ninguno = SinDescuento();

      expect(ninguno.superaUmbralSobre(Colones.de(63000)), isFalse);
      expect(ninguno.superaUmbralSobre(Colones.de(1)), isFalse);
      expect(ninguno.superaUmbralSobre(Colones.cero), isFalse);
    });

    test('una base de ₡0 no dispara, ni con descuento en colones', () {
      expect(DescuentoMonto(5000).superaUmbralSobre(Colones.cero), isFalse);
      expect(DescuentoPorcentaje(100).superaUmbralSobre(Colones.cero), isFalse);
    });
  });

  group('el 100 % dispara, y con eso se cierra el caso borde de la historia', () {
    test('sobre una base con valor', () {
      expect(DescuentoPorcentaje(100).superaUmbralSobre(Colones.de(63000)), isTrue);
    });
  });
}
