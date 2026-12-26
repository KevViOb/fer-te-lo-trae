import 'dart:io';

import '../../../nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import '../../../nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import '../../../nucleo/dominio/sincronizacion/direccion_de_equipo.dart';
import '../../../nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'conexion_por_red_local.dart';
import 'espera_por_red_local.dart';
import 'red_local.dart';
import 'saludo.dart';

/// Conecta dos equipos que están en la misma red, sin servidor en el medio.
class TransportePorRedLocal implements TransporteSincronizacion {
  TransportePorRedLocal({
    required DerivadorDeClave derivador,
    required List<int> Function(int bytes) generarAzar,
    RedLocal red = const RedLocal(),
    TiemposDeRed tiempos = const TiemposDeRed(),
    int puerto = puertoDeSiempre,
    int puertoDeBusqueda = puertoDeSiempre,
  })  : _saludo = Saludo(derivador: derivador, generarAzar: generarAzar),
        _generarAzar = generarAzar,
        _red = red,
        _tiempos = tiempos,
        _puerto = puerto,
        _puertoDeBusqueda = puertoDeBusqueda;

  /// Fijo, para que la dirección que se escribe a mano sea lo más corta posible.
  static const int puertoDeSiempre = 28731;

  final Saludo _saludo;
  final List<int> Function(int bytes) _generarAzar;
  final RedLocal _red;
  final TiemposDeRed _tiempos;
  final int _puerto;
  final int _puertoDeBusqueda;

  @override
  Future<bool> hayRed() async => (await _red.direcciones()).isNotEmpty;

  @override
  Future<EsperaEnLaRed> esperar({
    required CodigoDeEmparejamiento codigo,
    required PorteroDeLaEspera portero,
  }) async {
    final List<InternetAddress> direcciones = await _red.direcciones();
    return EsperaPorRedLocal.abrir(
      codigo: codigo,
      portero: portero,
      saludo: _saludo,
      red: _red,
      tiempos: _tiempos,
      direcciones: direcciones,
      puerto: _puerto,
      puertoDeBusqueda: _puertoDeBusqueda,
    );
  }

  @override
  ConexionEnCurso conectar({
    required CodigoDeEmparejamiento codigo,
    DireccionDeEquipo? direccion,
  }) =>
      ConexionPorRedLocal(
        codigo: codigo,
        direccion: direccion,
        saludo: _saludo,
        generarAzar: _generarAzar,
        red: _red,
        tiempos: _tiempos,
        puerto: _puerto,
        puertoDeBusqueda: _puertoDeBusqueda,
      );
}
