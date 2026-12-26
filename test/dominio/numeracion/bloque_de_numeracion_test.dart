import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';

void main() {
  group('los tres tramos de la decisión', () {
    test('cada equipo tiene el tramo que el diseño le asigna', () {
      expect(EquipoDelNegocio.celularRafael.bloque.desde, 1);
      expect(EquipoDelNegocio.celularRafael.bloque.hasta, 4999);
      expect(EquipoDelNegocio.celularGabriela.bloque.desde, 5000);
      expect(EquipoDelNegocio.celularGabriela.bloque.hasta, 7999);
      expect(EquipoDelNegocio.computadora.bloque.desde, 8000);
      expect(EquipoDelNegocio.computadora.bloque.hasta, 9999);
    });

    test('no comparten ni un solo número', () {
      for (final EquipoDelNegocio uno in EquipoDelNegocio.values) {
        for (final EquipoDelNegocio otro in EquipoDelNegocio.values) {
          if (uno == otro) {
            continue;
          }
          final bool seSolapan =
              uno.bloque.desde <= otro.bloque.hasta && otro.bloque.desde <= uno.bloque.hasta;
          expect(
            seSolapan,
            isFalse,
            reason: 'Los tramos de ${uno.nombre} y ${otro.nombre} se pisan. Toda la garantía '
                'de la historia es que no se pisen: si se pisan, dos equipos pueden producir '
                'el mismo número.',
          );
        }
      }
    });

    test('son exactamente tres, ni uno más', () {
      expect(EquipoDelNegocio.values, hasLength(3));
    });

    test('la capacidad de cada tramo es la que la decisión usó para descartar ampliarlos', () {
      expect(EquipoDelNegocio.celularRafael.bloque.capacidad, 4999);
      expect(EquipoDelNegocio.celularGabriela.bloque.capacidad, 3000);
      expect(EquipoDelNegocio.computadora.bloque.capacidad, 2000);
    });
  });

  group('contiene', () {
    const BloqueDeNumeracion tramo = BloqueDeNumeracion(desde: 5000, hasta: 7999);

    test('los extremos están adentro', () {
      expect(tramo.contiene(5000), isTrue);
      expect(tramo.contiene(7999), isTrue);
    });

    test('los vecinos de los extremos están afuera', () {
      expect(tramo.contiene(4999), isFalse);
      expect(tramo.contiene(8000), isFalse);
    });
  });

  group('siguienteTras', () {
    const BloqueDeNumeracion tramo = BloqueDeNumeracion(desde: 8000, hasta: 9999);

    test('el primero es el inicio del tramo', () {
      expect(tramo.siguienteTras(7999), 8000);
    });

    test('después va uno a uno, sin huecos', () {
      expect(tramo.siguienteTras(8000), 8001);
      expect(tramo.siguienteTras(9998), 9999);
    });

    test('se saltea los que ya están usados, y un hueco no consume lo del medio', () {
      expect(tramo.siguienteTras(8000, <int>{8001, 8002, 8003}), 8004);
      expect(tramo.siguienteTras(8000, <int>{9999}), 8001);
      expect(tramo.siguienteTras(8000, <int>{8001, 8003}), 8002);
    });
  });

  group('estadoTras — el umbral de cien, en el borde', () {
    const BloqueDeNumeracion tramo = BloqueDeNumeracion(desde: 1, hasta: 4999);

    test('el umbral es cien y está escrito una sola vez', () {
      expect(BloqueDeNumeracion.umbralDeAviso, 100);
    });

    test('con exactamente cien restantes todavía no avisa', () {
      final EstadoDeTramo estado = tramo.estadoTras(4899);
      expect(estado, isA<Holgado>());
      expect(estado.restantes, 100);
    });

    test('con noventa y nueve restantes avisa, y dice cuántos quedan', () {
      final EstadoDeTramo estado = tramo.estadoTras(4900);
      expect(estado, isA<PorAgotarse>());
      expect(estado.restantes, 99);
    });

    test('con uno restante avisa: ese último se entrega y es válido', () {
      final EstadoDeTramo estado = tramo.estadoTras(4998);
      expect(estado, isA<PorAgotarse>());
      expect(estado.restantes, 1);
    });

    test('recién cuando se entregó el último queda agotado', () {
      final EstadoDeTramo estado = tramo.estadoTras(4999);
      expect(estado, isA<Agotado>());
      expect(estado.restantes, 0);
    });

    test('un tramo recién nacido está holgado y tiene su capacidad entera', () {
      final EstadoDeTramo estado = tramo.estadoTras(0);
      expect(estado, isA<Holgado>());
      expect(estado.restantes, 4999);
    });

    test('un número que ya está usado más adelante no es uno que quede', () {
      expect(tramo.estadoTras(4898, <int>{4999}), isA<Holgado>());
      expect(tramo.estadoTras(4899, <int>{4999}).restantes, 99);
      expect(tramo.estadoTras(4899, <int>{4999}), isA<PorAgotarse>());
      expect(tramo.estadoTras(4997, <int>{4998, 4999}), isA<Agotado>());
    });

    test('los usados de atrás, y los de otro tramo, no cuentan', () {
      expect(tramo.estadoTras(4900, <int>{4899, 4900, 5000}).restantes, 99);
    });
  });

  group('igualdad', () {
    test('dos tramos con los mismos extremos son el mismo', () {
      expect(
        const BloqueDeNumeracion(desde: 1, hasta: 4999),
        const BloqueDeNumeracion(desde: 1, hasta: 4999),
      );
    });

    test('dos tramos distintos no son iguales', () {
      expect(
        const BloqueDeNumeracion(desde: 1, hasta: 4999),
        isNot(const BloqueDeNumeracion(desde: 5000, hasta: 7999)),
      );
    });
  });
}
