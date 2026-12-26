import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/huella.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';

import 'equipo_de_prueba.dart';
import 'registros_de_prueba.dart';

const int _semilla = 32;
const int _casos = 600;

/// Cómo se ve un conflicto, para comparar el de un lado con el del otro.
String _visto(Conflicto conflicto) => switch (conflicto) {
      ConflictoDeVenta() => '${conflicto.gana.escritura} | ${conflicto.pierde.escritura}',
      ConflictoDeCliente() => '${conflicto.id} ${conflicto.codigo} ${conflicto.campos}',
    };

void main() {
  late Map<String, int> veces;
  void contar(String caso, [int cuantas = 1]) => veces[caso] = (veces[caso] ?? 0) + cuantas;

  /// Un mundo al azar.
  void mundo(int semilla, {required bool conEmpates}) {
    final Random azar = Random(semilla);
    final Testigo testigo = Testigo();
    final List<Equipo> equipos = <Equipo>[
      for (final (String nombre, int desde) in <(String, int)>[('m', 1), ('f', 5000), ('pc', 8000)])
        Equipo(nombre, desde, azar, testigo,

            desfase: conEmpates ? 0 : azar.nextInt(5 * 60 * 1000)),
    ];
    int ahora = t0;

    (PlanDeFusion, PlanDeFusion) juntar(Equipo uno, Equipo otro) {
      final (PlanDeFusion a, PlanDeFusion b) = uno.sincronizarCon(otro);
      expect(a.conflictos.map(_visto), b.conflictos.map(_visto), reason: 'semilla $semilla');
      contar('conflicto de venta', a.conflictos.whereType<ConflictoDeVenta>().length);
      contar('conflicto de cliente', a.conflictos.whereType<ConflictoDeCliente>().length);
      contar('con la misma marca', a.conflictos.whereType<ConflictoDeVenta>()
          .where((ConflictoDeVenta c) => c.gana.marca == c.pierde.marca).length);
      contar('un día pasado cambió', a.diasQueCambian.length);
      for (final AvisoDeFusion aviso in <AvisoDeFusion>[...a.avisos, ...b.avisos]) {
        contar(switch (aviso) {
          VentaQuedoAnulada(porDevolver: null) => 'anulada y corregida en el otro',
          VentaQuedoAnulada() => 'anulada y con plata por devolver',
          SeCobroDeMas(porCorreccion: true) => 'corregida por debajo de lo abonado',
          SeCobroDeMas() => 'cobrada dos veces',
          AbonoDeOtroCliente() => 'corregida a otro cliente',
          CotizacionVendidaDeMas() => 'cotización vendida dos veces',
          ClienteTalVezRepetido() => 'cliente tal vez repetido',
        });
      }
      return (a, b);
    }

    for (int i = 0; i < 2; i++) {
      equipos[0]
        ..registrarCliente(ahora)
        ..emitir(ahora)
        ..cotizar(ahora);
    }
    juntar(equipos[0], equipos[2]);
    juntar(equipos[1], equipos[2]);

    for (int i = 0; i < 24; i++) {
      ahora += conEmpates
          ? azar.nextInt(2)
          : <int>[1, 1000, 60 * 1000, 20 * 60 * 60 * 1000][azar.nextInt(4)];
      if (azar.nextInt(8) == 0) {
        final List<Equipo> dos = (equipos.toList()..shuffle(azar)).take(2).toList();
        juntar(dos[0], dos[1]);
      } else {
        equipos[azar.nextInt(3)].trabajar(ahora);
      }
    }

    final [Equipo uno, Equipo medio, Equipo otro] = equipos.toList()..shuffle(azar);
    juntar(uno, medio);
    juntar(otro, medio);
    juntar(uno, medio);
    final Set<String> huellas = <String>{
      for (final Equipo equipo in equipos)
        huellaDelConjunto(equipo.tiene.indice(resumen), resumen),
    };
    expect(huellas, hasLength(1), reason: 'semilla $semilla');

    final (PlanDeFusion a, PlanDeFusion b) = uno.sincronizarCon(otro);
    expect(sinCambios(a) && sinCambios(b), isTrue, reason: 'semilla $semilla');
    expect(a.avisos.followedBy(b.avisos), isEmpty);

    _nadaSePerdio(uno, testigo, semilla);
    if (conEmpates) {
      return;
    }

    for (final String id in testigo.ventas) {
      final RegistroDeVenta queda = uno.tiene.ventas[id]!;
      final Set<String> explicadas = <String>{
        ...testigo.linaje(id, queda.version),
        for (final VersionDeVenta una in testigo.descartadas[id] ?? <VersionDeVenta>[])
          ...testigo.linaje(id, una),
      };
      for (final RegistroDeVenta version in testigo.versiones[id]!) {
        expect(explicadas, contains(version.version.escritura),
            reason: 'semilla $semilla: una versión de $id se perdió sin aviso');
      }
    }
  }

  setUp(() => veces = <String, int>{});

  test('terminan iguales y no se pierde nada, en cualquier orden', () {
    for (int i = 0; i < _casos; i++) {
      mundo(_semilla + i, conEmpates: false);
    }
    printOnFailure('$veces');
    for (final String caso in <String>[
      'conflicto de venta',
      'conflicto de cliente',
      'anulada y corregida en el otro',
      'anulada y con plata por devolver',
      'corregida por debajo de lo abonado',
      'cobrada dos veces',
      'corregida a otro cliente',
      'cotización vendida dos veces',
      'cliente tal vez repetido',
      'un día pasado cambió',
    ]) {
      expect(veces[caso] ?? 0, greaterThan(30), reason: '«$caso» casi no sale: $veces');
    }
  });

  test('con todo pasando en el mismo milisegundo, también', () {
    for (int i = 0; i < _casos; i++) {
      mundo(100000 + i, conEmpates: true);
    }
    expect(veces['con la misma marca'], greaterThan(100), reason: '$veces');
  });
}

/// Lo que pasó en cualquiera de los tres está en todos, y lo que tenía que ganar ganó.
void _nadaSePerdio(Equipo equipo, Testigo testigo, int semilla) {
  final Map<String, RegistroDeVenta> ventas = equipo.tiene.ventas;
  expect(ventas.keys.toSet(), testigo.ventas, reason: 'semilla $semilla');
  expect(equipo.tiene.clientes.keys.toSet(), testigo.clientes);
  expect(
    <String, String>{
      for (final RegistroDeAsiento uno in equipo.tiene.asientos.values) uno.id: uno.escritura,
    },
    testigo.asientos,
    reason: 'semilla $semilla: un asiento se perdió o cambió por el camino',
  );
  final Map<String, String> abonos = <String, String>{
    for (final RegistroDeVenta venta in ventas.values)
      for (final RegistroDeAbono abono in venta.abonos) abono.id: abono.escritura,
  };
  expect(
    abonos,
    <String, String>{
      for (final RegistroDeAbono abono in testigo.abonos.values) abono.id: abono.escritura,
    },
    reason: 'semilla $semilla: se perdió un abono',
  );
  for (final RegistroDeVenta venta in ventas.values) {
    expect(venta.version.estaAnulada, testigo.anuladas.contains(venta.id));
    expect(venta.abonado.monto,
        venta.version.fiado.monto - venta.saldo.monto + venta.cobradoDeMas.monto);
  }
  for (final String id in testigo.convertidas) {
    expect(equipo.tiene.cotizaciones[id]!.convertida, isTrue);
  }
  for (final RegistroDeCliente cliente in equipo.tiene.clientes.values) {
    expect(cliente.versionesPrevias.every((int marca) => marca < cliente.marca), isTrue);
  }
}
