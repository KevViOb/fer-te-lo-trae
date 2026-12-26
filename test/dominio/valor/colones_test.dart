import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

void main() {
  group('Colones — construcción', () {
    test('se construye desde un entero y guarda ese entero', () {
      expect(Colones.de(63000).monto, 63000);
      expect(Colones.de(63000).monto, isA<int>());
    });

    test('cero es un importe legítimo: un artículo de obsequio dentro de una venta', () {
      expect(Colones.de(0).monto, 0);
      expect(Colones.cero.monto, 0);
    });

    test('un importe negativo no se puede construir', () {
      expect(() => Colones.de(-1), throwsA(isA<ImporteNegativo>()));
      expect(() => Colones.de(-30000), throwsA(isA<ImporteNegativo>()));
    });
  });

  group('Colones — aritmética entera', () {
    test('suma', () {
      expect(Colones.de(30000) + Colones.de(23000), Colones.de(53000));
      expect(Colones.de(53000) + Colones.de(10000), Colones.de(63000));
    });

    test('sumar cero deja el importe igual', () {
      expect(Colones.de(63000) + Colones.cero, Colones.de(63000));
    });

    test('resta', () {
      expect(Colones.de(63000) - Colones.de(3000), Colones.de(60000));
    });

    test('restar más de lo que hay no da negativo: lanza', () {
      expect(
        () => Colones.de(1000) - Colones.de(1001),
        throwsA(isA<ImporteNegativo>()),
      );
    });

    test('multiplicar por una cantidad', () {
      expect(Colones.de(23000).porCantidad(3), Colones.de(69000));
      expect(Colones.de(23000).porCantidad(1), Colones.de(23000));
    });

    test('multiplicar hasta desbordar no produce un importe negativo, ni uno que dio la vuelta', () {
      for (final (int precio, int cantidad) in <(int, int)>[
        (9223372036854775807, 2),
        (1 << 32, 1 << 32),
        (1 << 62, 4),
      ]) {
        expect(
          () => Colones.de(precio).porCantidad(cantidad),
          throwsA(isA<ImporteExcesivo>()),
          reason: '$precio × $cantidad',
        );
      }
    });

    test('el tope entra, y un colón más no', () {
      expect(Colones.tope, 999999999999);
      expect(Colones.de(Colones.tope).porCantidad(1).monto, Colones.tope);
      expect(Colones.de(333333333333).porCantidad(3).monto, Colones.tope);
      for (final (int precio, int cantidad) in <(int, int)>[
        (Colones.tope + 1, 1),
        (500000000000, 2),
        (333333333334, 3),
      ]) {
        expect(
          () => Colones.de(precio).porCantidad(cantidad),
          throwsA(isA<ImporteExcesivo>()
              .having((ImporteExcesivo e) => e.motivo, 'motivo', contains('₡999 999 999 999'))),
          reason: '$precio × $cantidad',
        );
      }
    });

    test('una cantidad que pasa del tope no entra ni regalada', () {
      expect(Colones.cero.porCantidad(Colones.tope), Colones.cero);
      expect(() => Colones.cero.porCantidad(Colones.tope + 1), throwsA(isA<CantidadInvalida>()));
    });

    test('una suma sí puede pasar del tope: es el cierre de un día', () {
      final Colones dos = Colones.de(Colones.tope) + Colones.de(Colones.tope);
      expect(dos.monto, 2 * Colones.tope);
      expect(dos.pasaDelTope, isTrue);
      expect(Colones.de(Colones.tope).pasaDelTope, isFalse);
    });

    test('sumar hasta desbordar tampoco', () {
      final Colones enorme = Colones.de(9223372036854775807);

      expect(() => enorme + Colones.de(1), throwsA(isA<ImporteNegativo>()));
    });

    test('una cantidad de cero o negativa no es una cantidad', () {
      expect(() => Colones.de(23000).porCantidad(0), throwsA(isA<CantidadInvalida>()));
      expect(() => Colones.de(23000).porCantidad(-2), throwsA(isA<CantidadInvalida>()));
    });

    test('el ejemplo de referencia da 63 000 sin descuentos', () {
      final Colones tenis = Colones.de(30000);
      final Colones sudadera = Colones.de(23000);
      final Colones servicio = Colones.de(10000);

      expect(tenis + sudadera + servicio, Colones.de(63000));
    });
  });

  group('Colones — porcentaje y redondeo', () {
    test('un porcentaje exacto no necesita redondear', () {
      expect(Colones.de(30000).porcentaje(10), Colones.de(3000));
      expect(Colones.de(23000).porcentaje(10), Colones.de(2300));
    });

    test('medio colón sube, y lo de abajo baja', () {
      expect(Colones.de(24).porcentaje(10), Colones.de(2));
      expect(Colones.de(25).porcentaje(10), Colones.de(3));
      expect(Colones.de(26).porcentaje(10), Colones.de(3));
    });

    test('una fracción cualquiera cae al colón más cercano', () {
      expect(Colones.de(333).porcentaje(33), Colones.de(110));
      expect(Colones.de(777).porcentaje(7), Colones.de(54));
      expect(Colones.de(1999).porcentaje(15), Colones.de(300));
    });

    test('el 100 % da exactamente la base, nunca más', () {
      expect(Colones.de(30000).porcentaje(100), Colones.de(30000));
      expect(Colones.de(1).porcentaje(100), Colones.de(1));
      expect(Colones.de(7).porcentaje(100), Colones.de(7));
    });

    test('el 1 % de un importe chico redondea en vez de perderse', () {
      expect(Colones.de(49).porcentaje(1), Colones.cero);
      expect(Colones.de(50).porcentaje(1), Colones.de(1));
    });

    test('el porcentaje de cero es cero', () {
      expect(Colones.cero.porcentaje(50), Colones.cero);
    });

    test('no desborda al multiplicar por los puntos', () {
      expect(Colones.de(1000000000000000).porcentaje(10), Colones.de(100000000000000));
      expect(Colones.de(999999999999999).porcentaje(50), Colones.de(500000000000000));
    });

    test('un importe por encima de 2⁵³ vuelve exacto, cosa que un double no logra', () {
      expect(Colones.de(9007199254740993).porcentaje(100).monto, 9007199254740993);
    });
  });

  group('Colones — igualdad', () {
    test('dos importes con el mismo entero son el mismo importe', () {
      expect(Colones.de(1000), Colones.de(1000));
      expect(Colones.de(1000).hashCode, Colones.de(1000).hashCode);
    });

    test('dos importes distintos no lo son', () {
      expect(Colones.de(1000), isNot(Colones.de(1001)));
    });
  });

  group('Colones — presentación', () {
    test('lleva el símbolo del colón', () {
      expect(Colones.de(1000).presentado, startsWith('₡'));
    });

    test('separa los miles', () {
      expect(Colones.de(1000).presentado, '₡1 000');
      expect(Colones.de(63000).presentado, '₡63 000');
      expect(Colones.de(1234567).presentado, '₡1 234 567');
    });

    test('los importes de menos de mil no llevan separador', () {
      expect(Colones.de(0).presentado, '₡0');
      expect(Colones.de(1).presentado, '₡1');
      expect(Colones.de(999).presentado, '₡999');
    });

    test('el símbolo es presentación y no dato', () {
      final Colones importe = Colones.de(63000);

      expect(importe.monto, 63000);
      expect(importe.monto.toString(), isNot(contains('₡')));
    });
  });
}
