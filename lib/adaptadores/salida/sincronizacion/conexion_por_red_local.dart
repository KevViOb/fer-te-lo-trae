import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../../nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import '../../../nucleo/dominio/sincronizacion/direccion_de_equipo.dart';
import '../../../nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'busqueda_en_la_red.dart';
import 'canal_cifrado.dart';
import 'rechazo.dart';
import 'red_local.dart';
import 'saludo.dart';
import 'tramas.dart';

/// El lado que escribe el código.
class ConexionPorRedLocal implements ConexionEnCurso {
  /// Empieza al crearse.
  ConexionPorRedLocal({
    required CodigoDeEmparejamiento codigo,
    required DireccionDeEquipo? direccion,
    required Saludo saludo,
    required List<int> Function(int bytes) generarAzar,
    required RedLocal red,
    required TiemposDeRed tiempos,
    required int puerto,
    required int puertoDeBusqueda,
  })  : _codigo = codigo,
        _saludo = saludo,
        _generarAzar = generarAzar,
        _red = red,
        _tiempos = tiempos,
        _puertoDeBusqueda = puertoDeBusqueda {
    _resultado.future.ignore();
    unawaited(_trabajar(direccion, puerto));
  }

  /// Con cuántos equipos se prueba el código.
  static const int _maximoDeIntentos = 5;

  final Saludo _saludo;
  final List<int> Function(int bytes) _generarAzar;
  final RedLocal _red;
  final TiemposDeRed _tiempos;
  final int _puertoDeBusqueda;

  CodigoDeEmparejamiento? _codigo;
  final Completer<CanalSeguro> _resultado = Completer<CanalSeguro>();
  final Completer<void> _cancelada = Completer<void>();

  /// Lo que hay que cortar si se cancela ahora.
  void Function() _cortar = () {};

  @override
  Future<CanalSeguro> get canal => _resultado.future;

  @override
  Future<void> cancelar() async {
    if (_resultado.isCompleted) {
      return;
    }
    _resultado.completeError(const ConexionCancelada());
    _codigo = null;
    _cancelada.complete();
    _cortar();
  }

  Future<void> _trabajar(DireccionDeEquipo? direccion, int puerto) async {
    try {
      final CanalSeguro canal =
          direccion == null ? await _buscar() : await _ir(direccion, puerto);
      if (_resultado.isCompleted) {
        await canal.cerrar();
      } else {
        _resultado.complete(canal);
      }
    } on FalloDeConexion catch (fallo) {
      if (!_resultado.isCompleted) {
        _resultado.completeError(fallo);
      }
    }
    _codigo = null;
  }

  Future<CanalSeguro> _ir(DireccionDeEquipo direccion, int puerto) {
    final InternetAddress destino = InternetAddress(direccion.anfitrion);
    if (!_red.admite(destino)) {
      throw const DireccionFueraDeLaRed();
    }
    return _probarCon(destino, direccion.puerto ?? puerto);
  }

  /// Prueba con cada uno que conteste.
  Future<CanalSeguro> _buscar() async {
    final BuscadorDeEquipos buscador = await BuscadorDeEquipos.abrir(
      red: _red,
      direcciones: await _red.direcciones(),
      puerto: _puertoDeBusqueda,
      entrePreguntas: _tiempos.entrePreguntas,
      generarAzar: _generarAzar,
    );
    final Completer<void> sinTiempo = Completer<void>();
    final Timer plazo = Timer(_tiempos.busqueda, sinTiempo.complete);
    FalloDeConexion fallo = const NadieContesto();
    try {
      for (int intentos = 0; intentos < _maximoDeIntentos; intentos++) {
        final (InternetAddress, int)? encontrado = await _siguiente(
            buscador, fallo is NadieContesto ? sinTiempo.future : Future<void>.delayed(_tiempos.respiro));
        if (encontrado == null) {
          break;
        }
        try {
          return await _probarCon(encontrado.$1, encontrado.$2);
        } on ConexionCancelada {
          rethrow;
        } on FalloDeConexion catch (nuevo) {
          fallo = _elQueMasDice(fallo, nuevo);
        }
      }
      throw fallo;
    } finally {
      plazo.cancel();
      buscador.cerrar();
    }
  }

  Future<(InternetAddress, int)?> _siguiente(BuscadorDeEquipos buscador, Future<void> limite) async {
    final (InternetAddress, int)? encontrado = await buscador.siguiente(
        limite: Future.any<void>(<Future<void>>[limite, _cancelada.future]));
    if (_cancelada.isCompleted) {
      throw const ConexionCancelada();
    }
    return encontrado;
  }

  /// Con varios equipos y varios motivos, se muestra el que más ayuda a quien está mirando.
  static FalloDeConexion _elQueMasDice(FalloDeConexion uno, FalloDeConexion otro) {
    int peso(FalloDeConexion fallo) => switch (fallo) {
          CodigoNoReconocido(quemado: true) => 6,
          CodigoNoReconocido() => 5,
          OtraFormaDeSaludar() => 4,
          OtroSeAdelanto() => 3,
          SeCortoAntesDeConectar() => 2,
          NadieContesto() => 1,
          DireccionFueraDeLaRed() || ConexionCancelada() => 0,
        };
    return peso(otro) > peso(uno) ? otro : uno;
  }

  Future<CanalSeguro> _probarCon(InternetAddress destino, int puerto) async {
    final ConexionDeTramas conexion = ConexionDeTramas(await _abrir(destino, puerto));
    _cortar = conexion.cerrar;
    try {
      return await _saludar(conexion);
    } on FalloDeConexion {
      conexion.cerrar();
      rethrow;
    } on ConexionDescartada {
      conexion.cerrar();
      throw _cancelada.isCompleted ? const ConexionCancelada() : const SeCortoAntesDeConectar();
    }
  }

  Future<Socket> _abrir(InternetAddress destino, int puerto) async {
    try {
      final ConnectionTask<Socket> intento = await Socket.startConnect(destino, puerto);
      _cortar = intento.cancel;
      final Timer plazo = Timer(_tiempos.conexion, intento.cancel);
      final Socket socket;
      try {
        socket = await intento.socket;
      } finally {
        plazo.cancel();
      }
      if (_cancelada.isCompleted) {
        socket.destroy();
        throw const ConexionCancelada();
      }
      return socket;
    } on SocketException {
      throw _cancelada.isCompleted ? const ConexionCancelada() : const NadieContesto();
    }
  }

  Future<CanalSeguro> _saludar(ConexionDeTramas conexion) async {
    final ParEfimero par = await _saludo.nuevoPar();
    final Trama hola = _saludo.hola(par);
    await conexion.enviar(hola);
    final Trama respuesta =
        await _leer(conexion, TipoDeTrama.respuesta, plazo: _tiempos.mensaje);
    final CodigoDeEmparejamiento? codigo = _codigo;
    if (codigo == null) {
      throw const ConexionCancelada();
    }
    final ClavesDelSaludo claves = await _saludo.derivar(
      propio: par,
      soyElQueConecta: true,
      codigo: codigo,
      hola: hola,
      respuesta: respuesta,
    );
    try {
      final Trama propia = await _saludo.pruebaDelQueConecta(claves);
      final Trama esperada = await _saludo.pruebaDelQueEspera(claves, propia);
      await conexion.enviar(propia);
      final Trama recibida =
          await _leer(conexion, TipoDeTrama.pruebaDelQueEspera, plazo: _tiempos.prueba);
      if (!Saludo.coinciden(esperada, recibida)) {
        throw const CodigoNoReconocido(quemado: false);
      }
      return CanalCifrado(
        conexion: conexion,
        claveDeSalida: Uint8List.fromList(claves.haciaElQueEspera),
        claveDeEntrada: Uint8List.fromList(claves.haciaElQueConecta),
        latido: _tiempos.latido,
        silencio: _tiempos.silencio,
      );
    } finally {
      claves.destruir();
    }
  }

  /// La trama de [tipo], o el motivo si el otro mandó un rechazo en su lugar.
  Future<Trama> _leer(ConexionDeTramas conexion, TipoDeTrama tipo,
      {required Duration plazo}) async {
    final Trama trama = await conexion.leer(maximo: Saludo.maximoDeLoDemas, plazo: plazo);
    if (trama.tipo == tipo) {
      return trama;
    }
    throw _motivo(trama);
  }

  static Exception _motivo(Trama trama) {
    if (trama.tipo != TipoDeTrama.rechazo || trama.cuerpo.length != 2) {
      return const ConexionDescartada();
    }
    for (final MotivoDeRechazo motivo in MotivoDeRechazo.values) {
      if (motivo.numero == trama.cuerpo[0]) {
        return switch (motivo) {
          MotivoDeRechazo.codigoNoReconocido => const CodigoNoReconocido(quemado: false),
          MotivoDeRechazo.codigoQuemado => const CodigoNoReconocido(quemado: true),
          MotivoDeRechazo.ocupado => const OtroSeAdelanto(),
          MotivoDeRechazo.otraVersion =>
            OtraFormaDeSaludar(hayQueActualizarEste: trama.cuerpo[1] > Saludo.version),
        };
      }
    }
    return const ConexionDescartada();
  }
}
