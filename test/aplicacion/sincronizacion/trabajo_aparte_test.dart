import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/sincronizacion/trabajo_en_otro_hilo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';

import '../../dominio/sincronizacion/registros_de_prueba.dart';
import 'datos_de_dos_equipos.dart';
import 'equipos_que_sincronizan.dart';

class _Contado implements TrabajoAparte {
  int veces = 0;

  @override
  Future<T> hacer<T>(T Function() trabajo) {
    veces++;
    return const TrabajoEnOtroHilo().hacer(trabajo);
  }
}

void main() {
  test('el adaptador trabaja en otro hilo y devuelve el resultado', () async {
    final int aca = Isolate.current.hashCode;
    expect(await const TrabajoEnOtroHilo().hacer(() => Isolate.current.hashCode), isNot(aca));
  });

  test('lo que lanza el trabajo llega tal cual', () async {
    await expectLater(
      const TrabajoEnOtroHilo()
          .hacer<void>(() => throw const RegistroIlegible(TipoDeRegistro.venta)),
      throwsA(isA<RegistroIlegible>()
          .having((RegistroIlegible e) => e.tipo, 'tipo', TipoDeRegistro.venta)),
    );
  });

  test('cada lado arma su plan por el puerto, y sincronizan igual', () async {
    final _Contado uno = _Contado();
    final _Contado otro = _Contado();
    final Lado pc = Lado(EquipoDelNegocio.computadora, deLaComputadora(), aparte: uno);
    final Lado celular = Lado(EquipoDelNegocio.celularGabriela, delCelular(), aparte: otro);
    final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
        await sincronizar(pc, celular);

    expect(a, isA<SincronizacionCompleta>());
    expect(b, isA<SincronizacionCompleta>());
    expect(uno.veces, 1);
    expect(otro.veces, 1);
    expect(pc.almacen.huella, celular.almacen.huella);
  });

  test('un plan que no cuadra, armado en otro hilo, se dice como ilegible', () async {
    final Lado pc = Lado(EquipoDelNegocio.computadora, <Registro>[venta()],
        aparte: const TrabajoEnOtroHilo());
    final Lado celular = Lado(EquipoDelNegocio.celularGabriela, const <Registro>[],
        aparte: const TrabajoEnOtroHilo());
    final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
        await sincronizar(pc, celular);

    expect(b, isA<LoRecibidoIlegible>());
    expect(a, isA<ElOtroNoPudoLeer>());
    expect(celular.almacen.incorporaciones, 0);
  });
}
