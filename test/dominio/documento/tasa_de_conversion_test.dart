import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';

void main() {
  group('los tres números del criterio de aceptación', () {
    test('conserva lo que entra y calcula lo que falta', () {
      const TasaDeConversion tasa =
          TasaDeConversion(entregadas: 10, convertidas: 4);

      expect(tasa.entregadas, 10);
      expect(tasa.convertidas, 4);
      expect(tasa.porcentaje, 40);
    });

    test('todas convertidas da exactamente 100, no 99 ni 101', () {
      const TasaDeConversion tasa =
          TasaDeConversion(entregadas: 7, convertidas: 7);

      expect(tasa.porcentaje, 100);
    });

    test('ninguna convertida sobre un denominador que no es cero da 0 %', () {
      const TasaDeConversion tasa =
          TasaDeConversion(entregadas: 12, convertidas: 0);

      expect(tasa.porcentaje, 0);
      expect(tasa.entregadas, 12);
    });
  });

  group('sin cotizaciones en el período, cero y sin dividir', () {
    test('cero entregadas da cero por ciento y no lanza', () {
      const TasaDeConversion tasa =
          TasaDeConversion(entregadas: 0, convertidas: 0);

      expect(tasa.porcentaje, 0);
      expect(tasa.entregadas, 0);
      expect(tasa.convertidas, 0);
    });
  });

  group('el redondeo es el de la decisión: medio hacia arriba, sin punto flotante', () {
    test('12,5 % sube a 13', () {
      expect(const TasaDeConversion(entregadas: 8, convertidas: 1).porcentaje, 13);
    });

    test('37,5 % sube a 38', () {
      expect(const TasaDeConversion(entregadas: 8, convertidas: 3).porcentaje, 38);
    });

    test('un tercio baja a 33 y dos tercios suben a 67', () {
      expect(const TasaDeConversion(entregadas: 3, convertidas: 1).porcentaje, 33);
      expect(const TasaDeConversion(entregadas: 3, convertidas: 2).porcentaje, 67);
    });

    test('una sola de muchas no se pierde en el redondeo', () {
      const TasaDeConversion tasa =
          TasaDeConversion(entregadas: 300, convertidas: 1);

      expect(tasa.porcentaje, 0);
      expect(tasa.convertidas, 1);
    });
  });

  group('el invariante de la cohorte', () {
    test('convertidas no puede superar a entregadas', () {
      expect(
        () => TasaDeConversion(entregadas: 2, convertidas: 3),
        throwsA(isA<AssertionError>()),
      );
    });

    test('un número negativo tampoco es una cantidad de documentos', () {
      expect(
        () => TasaDeConversion(entregadas: -1, convertidas: 0),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => TasaDeConversion(entregadas: 3, convertidas: -1),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
