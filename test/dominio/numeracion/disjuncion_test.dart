import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

/// Agota el tramo entregando número tras número, igual que lo hará el adaptador.
List<int> _agotar(BloqueDeNumeracion tramo) {
  final List<int> entregados = <int>[];
  int ultimo = tramo.desde - 1;
  while (tramo.estadoTras(ultimo) is! Agotado) {
    ultimo = tramo.siguienteTras(ultimo);
    entregados.add(ultimo);
  }
  return entregados;
}

void main() {
  group('los tres equipos agotando sus tramos completos', () {
    late Map<EquipoDelNegocio, List<int>> porEquipo;

    setUp(() {
      porEquipo = <EquipoDelNegocio, List<int>>{
        for (final EquipoDelNegocio equipo in EquipoDelNegocio.values)
          equipo: _agotar(equipo.bloque),
      };
    });

    test('cada uno entrega exactamente la capacidad de su tramo', () {
      for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) {
        expect(
          porEquipo[equipo], hasLength(equipo.bloque.capacidad),
          reason: '${equipo.nombre} entregó una cantidad distinta de su capacidad. Si entrega '
              'de menos, se pierden números; si entrega de más, sale del tramo y pisa al '
              'equipo vecino.',
        );
      }
    });

    test('cada uno empieza y termina donde dice el diseño', () {
      for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) {
        expect(porEquipo[equipo]!.first, equipo.bloque.desde);
        expect(porEquipo[equipo]!.last, equipo.bloque.hasta);
      }
    });

    test('ninguno se sale de su tramo', () {
      for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) {
        for (final int numero in porEquipo[equipo]!) {
          expect(equipo.bloque.contiene(numero), isTrue);
        }
      }
    });

    test('la unión de los tres no tiene un solo número repetido', () {
      final List<int> todos = <int>[
        for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) ...porEquipo[equipo]!,
      ];
      expect(
        todos.toSet(), hasLength(todos.length),
        reason: 'Hay al menos un número que dos equipos podrían producir. Es el riesgo principal, '
            'que el proyecto da por cerrado por construcción.',
      );
    });

    test('los 9999 números caen sin huecos entre 1 y 9999', () {
      final Set<int> todos = <int>{
        for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) ...porEquipo[equipo]!,
      };
      expect(todos, hasLength(9999));
      expect(todos.reduce((int a, int b) => a < b ? a : b), 1);
      expect(todos.reduce((int a, int b) => a > b ? a : b), 9999);
    });
  });

  test('las dos series de un mismo equipo sí comparten enteros, y es correcto', () {
    final List<int> facturas = _agotar(EquipoDelNegocio.computadora.bloque);
    final List<int> cotizaciones = _agotar(EquipoDelNegocio.computadora.bloque);
    expect(facturas, equals(cotizaciones));
    expect(SerieDeNumeracion.facturas.prefijo,
        isNot(SerieDeNumeracion.cotizaciones.prefijo));
  });
}
