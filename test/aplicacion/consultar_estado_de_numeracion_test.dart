import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_estado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

/// Lleva la cuenta de verdad, para que se note si alguien consume al consultar.
class _SecuenciasQueCuentan implements SecuenciaDeDocumentos {
  static const BloqueDeNumeracion bloque = BloqueDeNumeracion(desde: 1, hasta: 4999);

  int ultimoAsignado = 0;
  int consultas = 0;
  bool registrado = true;

  @override
  Future<void> iniciar(BloqueDeNumeracion b, UnidadDeTrabajo uow) async {
    ultimoAsignado = b.desde - 1;
  }

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async {
    if (!registrado) {
      throw const DispositivoNoRegistrado();
    }
    consultas++;
    return bloque.estadoTras(ultimoAsignado);
  }

  @override
  Future<ResultadoDeNumeracion> siguiente(
      SerieDeNumeracion serie, UnidadDeTrabajo uow) async {
    ultimoAsignado = bloque.siguienteTras(ultimoAsignado);
    return NumeroAsignado(
      numero: NumeroDeDocumento(serie: serie, valor: ultimoAsignado),
      estado: bloque.estadoTras(ultimoAsignado),
    );
  }

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
}

void main() {
  test('consultar no mueve el consecutivo, por más veces que se pregunte', () async {
    final _SecuenciasQueCuentan secuencias = _SecuenciasQueCuentan();
    final ConsultarEstadoDeNumeracion caso = ConsultarEstadoDeNumeracion(secuencias);

    for (int i = 0; i < 5; i++) {
      await caso.de(SerieDeNumeracion.facturas);
    }

    expect(secuencias.consultas, 5);
    expect(
      secuencias.ultimoAsignado,
      0,
      reason: 'Consultar consumió números. La vista previa de la historia abriría un hueco en '
          'el correlativo cada vez que alguien mira y se arrepiente.',
    );
  });

  test('devuelve el mismo estado que se obtendría al pedir', () async {
    final _SecuenciasQueCuentan secuencias = _SecuenciasQueCuentan();
    final ConsultarEstadoDeNumeracion caso = ConsultarEstadoDeNumeracion(secuencias);

    final EstadoDeTramo antesDePedir = await caso.de(SerieDeNumeracion.facturas);
    expect(antesDePedir, isA<Holgado>());
    expect(antesDePedir.restantes, 4999);

    await secuencias.siguiente(SerieDeNumeracion.facturas, await _unaUnidad());

    final EstadoDeTramo despues = await caso.de(SerieDeNumeracion.facturas);
    expect(despues.restantes, 4998);
  });

  test('sin dispositivo registrado propaga el fallo en vez de inventar un estado', () async {
    final _SecuenciasQueCuentan secuencias = _SecuenciasQueCuentan()..registrado = false;
    final ConsultarEstadoDeNumeracion caso = ConsultarEstadoDeNumeracion(secuencias);

    await expectLater(
      caso.de(SerieDeNumeracion.facturas),
      throwsA(isA<DispositivoNoRegistrado>()),
    );
  });
}

/// Una unidad de trabajo cualquiera, para el doble que no la mira.
Future<UnidadDeTrabajo> _unaUnidad() =>
    EjecutorDeTransacciones(_MotorDirecto()).en((UnidadDeTrabajo uow) async => uow);

class _MotorDirecto implements MotorTransaccional {
  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) =>
      trabajo('sin base');
}
