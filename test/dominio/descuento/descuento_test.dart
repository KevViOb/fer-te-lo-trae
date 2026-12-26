import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

void main() {
  group('SinDescuento', () {
    test('sobre cualquier base da cero', () {
      const SinDescuento ninguno = SinDescuento();

      expect(ninguno.montoSobre(Colones.de(63000)), Colones.cero);
      expect(ninguno.montoSobre(Colones.de(1)), Colones.cero);
      expect(ninguno.montoSobre(Colones.cero), Colones.cero);
    });

    test('restarlo de la base deja la base igual', () {
      const SinDescuento ninguno = SinDescuento();
      final Colones base = Colones.de(63000);

      expect(base - ninguno.montoSobre(base), base);
    });

    test('se persiste como NINGUNO con valor cero', () {
      const SinDescuento ninguno = SinDescuento();

      expect(ninguno.tipoPersistido, 'NINGUNO');
      expect(ninguno.valorPersistido, 0);
    });

    test('dos «sin descuento» son el mismo descuento', () {
      expect(const SinDescuento(), const SinDescuento());
      expect(const SinDescuento().hashCode, const SinDescuento().hashCode);
    });
  });

  group('el cálculo del descuento de una línea', () {
    test('R1 · sin descuento, el monto es cero', () {
      expect(const SinDescuento().montoSobre(Colones.de(30000)), Colones.cero);
    });

    test('R2 · monto fijo que no supera el precio', () {
      expect(DescuentoMonto(5000).montoSobre(Colones.de(30000)), Colones.de(5000));
    });

    test('R3 · monto fijo que supera el precio se topa en el precio', () {
      expect(DescuentoMonto(8000).montoSobre(Colones.de(5000)), Colones.de(5000));
    });

    test('R4 · porcentaje', () {
      expect(DescuentoPorcentaje(10).montoSobre(Colones.de(30000)), Colones.de(3000));
    });

    test('el porcentaje nunca supera su base, que es lo que borra la R5', () {
      for (final int base in <int>[1, 7, 999, 30000]) {
        expect(
          DescuentoPorcentaje(100).montoSobre(Colones.de(base)),
          Colones.de(base),
          reason: 'el 100 % de $base tiene que ser exactamente $base',
        );
      }
    });
  });

  group('DescuentoMonto', () {
    test('guarda su valor y lo declara para la base de datos', () {
      final DescuentoMonto diez = DescuentoMonto(10000);

      expect(diez.valor, Colones.de(10000));
      expect(diez.tipoPersistido, 'MONTO');
      expect(diez.valorPersistido, 10000);
    });

    test('un descuento igual al precio deja la línea en cero, y no es un error', () {
      expect(DescuentoMonto(5000).montoSobre(Colones.de(5000)), Colones.de(5000));
    });

    test('un descuento de cero no se construye: eso es SinDescuento', () {
      expect(() => DescuentoMonto(0), throwsA(isA<DescuentoInvalido>()));
    });

    test('un descuento negativo no se construye', () {
      expect(() => DescuentoMonto(-1), throwsA(isA<DescuentoInvalido>()));
    });

    test('un descuento que pasa del tope no se construye', () {
      expect(DescuentoMonto(Colones.tope).valor.monto, Colones.tope);
      expect(
        () => DescuentoMonto(Colones.tope + 1),
        throwsA(isA<DescuentoInvalido>()
            .having((DescuentoInvalido e) => e.mensaje, 'mensaje', Colones.motivoDelTope)),
      );
    });

    test('dos descuentos del mismo monto son iguales', () {
      expect(DescuentoMonto(5000), DescuentoMonto(5000));
      expect(DescuentoMonto(5000).hashCode, DescuentoMonto(5000).hashCode);
      expect(DescuentoMonto(5000), isNot(DescuentoMonto(6000)));
    });

    test('no es igual a un porcentaje aunque coincidan sobre una base', () {
      expect(DescuentoMonto(3000), isNot(DescuentoPorcentaje(10)));
    });
  });

  group('DescuentoPorcentaje', () {
    test('guarda sus puntos y los declara para la base de datos', () {
      final DescuentoPorcentaje diez = DescuentoPorcentaje(10);

      expect(diez.puntos, 10);
      expect(diez.tipoPersistido, 'PORCENTAJE');
      expect(diez.valorPersistido, 10);
    });

    test('redondea al colón más cercano, medio hacia arriba', () {
      expect(DescuentoPorcentaje(10).montoSobre(Colones.de(24)), Colones.de(2));
      expect(DescuentoPorcentaje(10).montoSobre(Colones.de(25)), Colones.de(3));
      expect(DescuentoPorcentaje(10).montoSobre(Colones.de(26)), Colones.de(3));
    });

    test('el 100 % deja la línea en cero', () {
      final Colones base = Colones.de(30000);
      expect(base - DescuentoPorcentaje(100).montoSobre(base), Colones.cero);
    });

    test('más de 100 puntos no se construye: se rechaza, no se limita', () {
      expect(() => DescuentoPorcentaje(101), throwsA(isA<DescuentoInvalido>()));
      expect(() => DescuentoPorcentaje(150), throwsA(isA<DescuentoInvalido>()));
    });

    test('cero o negativo tampoco', () {
      expect(() => DescuentoPorcentaje(0), throwsA(isA<DescuentoInvalido>()));
      expect(() => DescuentoPorcentaje(-10), throwsA(isA<DescuentoInvalido>()));
    });

    test('1 y 100 son los extremos admitidos', () {
      expect(DescuentoPorcentaje(1).puntos, 1);
      expect(DescuentoPorcentaje(100).puntos, 100);
    });

    test('dos porcentajes de los mismos puntos son iguales', () {
      expect(DescuentoPorcentaje(10), DescuentoPorcentaje(10));
      expect(DescuentoPorcentaje(10).hashCode, DescuentoPorcentaje(10).hashCode);
      expect(DescuentoPorcentaje(10), isNot(DescuentoPorcentaje(20)));
    });
  });
}
