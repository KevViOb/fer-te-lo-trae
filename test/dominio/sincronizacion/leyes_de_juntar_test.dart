import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/sincronizacion/juntar.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';

import 'registros_de_prueba.dart';

const int _semilla = 20261223;
const int _casos = 2000;

T _una<T>(Random azar, List<T> de) => de[azar.nextInt(de.length)];

List<int> _marcas(Random azar) =>
    <int>[for (int i = 1; i <= 4; i++) if (azar.nextInt(4) == 0) t0 + i];

/// De un montón chico, para que el mismo abono esté seguido en los dos.
List<RegistroDeAbono> _abonos(Random azar) => <RegistroDeAbono>[
      for (int i = 0; i < 5; i++)
        if (azar.nextInt(3) == 0)
          abono(500 * (i + 1) + (i == 4 ? azar.nextInt(2) : 0),
              id: 'abono-$i', en: t0 + i ~/ 2, cliente: i.isEven ? 'ana' : 'berta'),
    ];

RegistroDeVenta _venta(Random azar) {
  final int total = _una(azar, <int>[5000, 9000]);
  return venta(
    con: version(
      total: total,
      fiado: _una(azar, <int>[0, 2000, total]),
      cliente: _una(azar, <String>['ana', 'berta']),
      corregidaEn: _una(azar, <int?>[null, t0 + 1, t0 + 2, t0 + 3]),
      anulacion: azar.nextInt(3) == 0
          ? anulada(t0 + 1 + azar.nextInt(4), id: 'anulacion-${azar.nextInt(2)}')
          : null,
    ),
    abonos: azar.nextInt(3) == 0 ? const <RegistroDeAbono>[] : _abonos(azar),
    previas: _marcas(azar),
  );
}

RegistroDeCliente _cliente(Random azar) => cliente(
      nombre: _una(azar, <String>['Ana Mora', 'Ana M.']),
      whatsapp: _una(azar, <String?>[null, '8888-8888']),
      modificadoEn: _una(azar, <int?>[null, t0 + 1, t0 + 2]),
      previas: _marcas(azar),
    );

RegistroDeCotizacion _cotizacion(Random azar) => cotizacion(convertida: azar.nextBool());

void _leyes<T extends Registro>(
  String nombre,
  T Function(Random) alAzar,
  T Function(T, T) juntar, {
  required bool Function(T, T)? conflicto,
}) {
  group(nombre, () {
    test('en cualquier orden da lo mismo', () {
      final Random azar = Random(_semilla);
      for (int i = 0; i < _casos; i++) {
        final T a = alAzar(azar);
        final T b = alAzar(azar);
        expect(juntar(a, b).escritura, juntar(b, a).escritura, reason: 'caso $i');
        expect(conflicto?.call(a, b), conflicto?.call(b, a), reason: 'caso $i');
      }
    });

    test('agrupados de cualquier manera dan lo mismo', () {
      final Random azar = Random(_semilla + 1);
      for (int i = 0; i < _casos; i++) {
        final T a = alAzar(azar);
        final T b = alAzar(azar);
        final T c = alAzar(azar);
        expect(juntar(a, juntar(b, c)).escritura, juntar(juntar(a, b), c).escritura,
            reason: 'caso $i');
      }
    });

    test('juntar lo ya junto no cambia nada', () {
      final Random azar = Random(_semilla + 2);
      for (int i = 0; i < _casos; i++) {
        final T a = alAzar(azar);
        final T junto = juntar(a, alAzar(azar));
        expect(juntar(a, a).escritura, a.escritura, reason: 'caso $i');
        expect(juntar(junto, a).escritura, junto.escritura, reason: 'caso $i');
      }
    });
  });
}

void main() {
  _leyes<RegistroDeVenta>('ventas', _venta, juntarVentas, conflicto: ventasEnConflicto);
  _leyes<RegistroDeCliente>('clientes', _cliente, juntarClientes, conflicto: clientesEnConflicto);
  _leyes<RegistroDeCotizacion>('cotizaciones', _cotizacion, juntarCotizaciones, conflicto: null);

  test('los casos difíciles salen de verdad', () {
    final Random azar = Random(_semilla);
    final Map<String, int> veces = <String, int>{};
    void contar(String caso, bool pasa) => veces[caso] = (veces[caso] ?? 0) + (pasa ? 1 : 0);
    for (int i = 0; i < _casos; i++) {
      final RegistroDeVenta a = _venta(azar);
      final RegistroDeVenta b = _venta(azar);
      final RegistroDeVenta junta = juntarVentas(a, b);
      final bool misma = a.version.escritura == b.version.escritura;
      contar('una anulada y la otra no', a.version.estaAnulada != b.version.estaAnulada);
      contar('las dos anuladas', a.version.estaAnulada && b.version.estaAnulada);
      contar('misma marca, otra versión', a.marca == b.marca && !misma);
      contar('uno conocía la del otro',
          !misma && a.marca != b.marca && a.conocidas.contains(b.marca));
      contar('conflicto', ventasEnConflicto(a, b));
      contar('cobrado de más', junta.cobradoDeMas.monto > 0);
      contar('abonos solo en uno', junta.abonos.length > a.abonos.length);
      contar('cuenta sin fiado', junta.tieneCuenta && junta.version.fiado.monto == 0);
      contar('fiado sin abonos', junta.tieneCuenta && junta.abonos.isEmpty);
    }
    printOnFailure('$veces');
    for (final MapEntry<String, int> caso in veces.entries) {
      expect(caso.value, greaterThan(20), reason: '«${caso.key}» casi no sale: $veces');
    }
  });
}
