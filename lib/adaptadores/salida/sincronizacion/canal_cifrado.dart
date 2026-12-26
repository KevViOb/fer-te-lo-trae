import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../../../nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'cifrador_de_sentido.dart';
import 'tramas.dart';

/// El canal que se le entrega al núcleo.
class CanalCifrado implements CanalSeguro {
  /// Se queda con [conexion] y con las dos claves, y las suelta al cerrar.
  CanalCifrado({
    required ConexionDeTramas conexion,
    required Uint8List claveDeSalida,
    required Uint8List claveDeEntrada,
    required Duration latido,
    required Duration silencio,
  })  : _conexion = conexion,
        _salida = CifradorDeSentido(claveDeSalida),
        _entrada = CifradorDeSentido(claveDeEntrada) {
    _latidos = Timer.periodic(latido, (_) => _mandar(_esLatido, const <int>[]).ignore());
    unawaited(_conexion.fin.then((_) => _soltar()));
    unawaited(_escuchar(silencio));
  }

  static const int _esLatido = 0;
  static const int _esMensaje = 1;

  /// Un byte adentro del cifrado dice cuál de los dos es.
  static const int _largoDeLoQueEs = 1;

  static const int _maximoDeTrama =
      CanalSeguro.largoMaximo + _largoDeLoQueEs + CifradorDeSentido.sobrante;

  final ConexionDeTramas _conexion;
  final CifradorDeSentido _salida;
  final CifradorDeSentido _entrada;
  late final Timer _latidos;
  final Completer<void> _cerrado = Completer<void>();

  final Queue<Uint8List> _llegados = Queue<Uint8List>();
  final Queue<Completer<Uint8List>> _esperando = Queue<Completer<Uint8List>>();

  Future<void> _escuchar(Duration silencio) async {
    try {
      while (true) {
        final Uint8List claro =
            _entrada.abrir(await _conexion.leer(maximo: _maximoDeTrama, plazo: silencio));
        if (claro.isEmpty) {
          throw const ConexionDescartada();
        }
        if (claro.first == _esMensaje) {
          if (_llegados.length >= CanalSeguro.maximoSinLeer) {
            throw const ConexionDescartada();
          }
          _entregar(Uint8List.sublistView(claro, _largoDeLoQueEs));
        }
      }
    } on ConexionDescartada {
      _conexion.cerrar();
    }
  }

  void _entregar(Uint8List mensaje) {
    if (_esperando.isEmpty) {
      _llegados.add(mensaje);
    } else {
      _esperando.removeFirst().complete(mensaje);
    }
  }

  /// Cifra y pide el envío en el mismo paso, así el orden en que salen es el orden en que se
  /// contaron.
  Future<void> _mandar(int que, List<int> contenido) async {
    if (_conexion.cerrada) {
      throw const CanalCerrado();
    }
    try {
      await _conexion.enviar(_salida.cerrar(<int>[que, ...contenido]));
    } on ConexionDescartada {
      throw const CanalCerrado();
    }
  }

  @override
  Future<void> enviar(Uint8List mensaje) {
    if (mensaje.length > CanalSeguro.largoMaximo) {
      throw ArgumentError('Un mensaje lleva hasta ${CanalSeguro.largoMaximo} bytes y éste tiene '
          '${mensaje.length}');
    }
    return _mandar(_esMensaje, mensaje);
  }

  /// Lo que ya había llegado se entrega aunque el canal se cierre después.
  @override
  Future<Uint8List> recibir() {
    if (_llegados.isNotEmpty) {
      return Future<Uint8List>.value(_llegados.removeFirst());
    }
    if (_conexion.cerrada) {
      return Future<Uint8List>.error(const CanalCerrado());
    }
    final Completer<Uint8List> espera = Completer<Uint8List>();
    _esperando.add(espera);
    return espera.future;
  }

  @override
  Future<void> get cerrado => _cerrado.future;

  @override
  Future<void> cerrar() async {
    _llegados.clear();
    _conexion.cerrar();
    await cerrado;
  }

  /// El único lugar donde el canal termina, lo haya cerrado quien lo haya cerrado.
  void _soltar() {
    _latidos.cancel();
    _salida.destruir();
    _entrada.destruir();
    while (_esperando.isNotEmpty) {
      _esperando.removeFirst().completeError(const CanalCerrado());
    }
    _cerrado.complete();
  }
}
