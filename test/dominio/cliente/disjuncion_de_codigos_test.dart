import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';

/// Agota el tramo entregando código tras código, igual que lo hará el adaptador.
List<CodigoCliente> _agotar(BloqueDeNumeracion tramo) {
  final List<CodigoCliente> entregados = <CodigoCliente>[];
  int ultimo = tramo.desde - 1;
  while (tramo.estadoTras(ultimo) is! Agotado) {
    ultimo = tramo.siguienteTras(ultimo);
    entregados.add(CodigoCliente(ultimo));
  }
  return entregados;
}

void main() {
  group('los tres equipos agotando su tramo de códigos de cliente', () {
    late Map<EquipoDelNegocio, List<CodigoCliente>> porEquipo;

    setUp(() {
      porEquipo = <EquipoDelNegocio, List<CodigoCliente>>{
        for (final EquipoDelNegocio equipo in EquipoDelNegocio.values)
          equipo: _agotar(equipo.bloque),
      };
    });

    test('cada equipo entrega exactamente la capacidad de su tramo', () {
      for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) {
        expect(porEquipo[equipo], hasLength(equipo.bloque.capacidad));
      }
    });

    test('el primer código de cada equipo es el primero de su tramo', () {
      expect(porEquipo[EquipoDelNegocio.celularRafael]!.first.presentado, '0001');
      expect(porEquipo[EquipoDelNegocio.celularGabriela]!.first.presentado, '5000');
      expect(porEquipo[EquipoDelNegocio.computadora]!.first.presentado, '8000');
    });

    test('la unión de los tres conjuntos no tiene un solo código repetido', () {
      final List<int> todos = <int>[
        for (final EquipoDelNegocio equipo in EquipoDelNegocio.values)
          ...porEquipo[equipo]!.map((CodigoCliente c) => c.valor),
      ];

      expect(
        todos.toSet(),
        hasLength(todos.length),
        reason: 'Dos equipos produjeron el mismo código de cliente. Toda la garantía del '
            'H-01 es que no puedan: si pueden, después de sincronizar el código deja de '
            'identificar a nadie y la restricción de unicidad rechaza la fusión.',
      );
    });

    test('ningún código cae en el tramo de otro equipo', () {
      for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) {
        for (final CodigoCliente codigo in porEquipo[equipo]!) {
          expect(equipo.bloque.contiene(codigo.valor), isTrue);
          for (final EquipoDelNegocio otro in EquipoDelNegocio.values) {
            if (otro == equipo) {
              continue;
            }
            expect(otro.bloque.contiene(codigo.valor), isFalse);
          }
        }
      }
    });

    test('todos los códigos entran en cuatro dígitos', () {
      for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) {
        for (final CodigoCliente codigo in porEquipo[equipo]!) {
          expect(codigo.presentado, hasLength(CodigoCliente.digitos));
        }
      }
    });
  });
}
