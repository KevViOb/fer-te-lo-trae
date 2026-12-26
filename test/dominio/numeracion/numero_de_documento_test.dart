import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

void main() {
  group('cómo se presenta', () {
    test('el primer número del primer tramo lleva cuatro dígitos', () {
      const NumeroDeDocumento numero =
          NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1);
      expect(numero.presentado, 'F-0001');
    });

    test('los inicios de los otros dos tramos no llevan relleno de más', () {
      expect(
        const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 5000).presentado,
        'F-5000',
      );
      expect(
        const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8000).presentado,
        'F-8000',
      );
    });

    test('el último número posible entra en cuatro dígitos', () {
      expect(
        const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 9999).presentado,
        'F-9999',
      );
    });

    test('la cotización lleva su propia letra', () {
      expect(
        const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 1).presentado,
        'C-0001',
      );
    });

    test('toString es lo mismo que presentado, para que un mensaje no salga mal por descuido',
        () {
      const NumeroDeDocumento numero =
          NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 42);
      expect('$numero', 'C-0042');
    });
  });

  group('igualdad — es lo que el prefijo viene a resolver', () {
    test('el mismo entero en series distintas NO es el mismo número', () {
      expect(
        const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
        isNot(const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 1)),
      );
    });

    test('la misma serie y el mismo entero sí son el mismo número', () {
      expect(
        const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 7),
        const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 7),
      );
    });
  });

  group('la clave con la que cada serie se guarda', () {
    test('van y vuelven sin perderse', () {
      for (final SerieDeNumeracion serie in SerieDeNumeracion.values) {
        expect(SerieDeNumeracion.desdeClave(serie.clave), serie);
      }
    });

    test('las claves no llevan tildes ni mayúsculas', () {
      for (final SerieDeNumeracion serie in SerieDeNumeracion.values) {
        expect(serie.clave, matches(RegExp(r'^[a-z_]+$')));
      }
    });

    test('son exactamente dos series', () {
      expect(SerieDeNumeracion.values, hasLength(2));
    });
  });
}
