import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:fertelotrae/adaptadores/salida/sincronizacion/red_local.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/transporte_por_red_local.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/direccion_de_equipo.dart';
import 'package:fertelotrae/nucleo/seguridad/codigo_de_emparejamiento.dart';

import '../../aplicacion/dobles.dart';

/// Azar repetible, y distinto en cada pedido.
List<int> Function(int) azarDePrueba(int semilla) {
  final Random azar = Random(semilla);
  return (int bytes) => List<int>.generate(bytes, (_) => azar.nextInt(256));
}

/// Un equipo en su propia dirección de la máquina.
class RedDePrueba extends RedLocal {
  const RedDePrueba(
    this.propia, {
    this.pregunta = const <String>[],
    this.todosSonDeAfuera = false,
    this.abiertos,
  });

  final String propia;

  /// A quiénes les pregunta en lugar de difundir.
  final List<String> pregunta;

  /// Como si nadie estuviera en una red privada.
  final bool todosSonDeAfuera;

  /// Si está, acá van quedando los sockets de la búsqueda, para que la prueba les haga algo.
  final List<RawDatagramSocket>? abiertos;

  @override
  Future<RawDatagramSocket> abrirBusqueda(InternetAddress direccion, int puerto) async {
    final RawDatagramSocket socket = await super.abrirBusqueda(direccion, puerto);
    abiertos?.add(socket);
    return socket;
  }

  @override
  InternetAddress get dondeSePregunta => InternetAddress(propia);

  @override
  Future<List<InternetAddress>> direcciones() async => <InternetAddress>[InternetAddress(propia)];

  @override
  bool admite(InternetAddress direccion) => direccion.isLoopback && !todosSonDeAfuera;

  @override
  List<InternetAddress> destinosDesde(InternetAddress propia) =>
      pregunta.map(InternetAddress.new).toList();
}

const String equipoA = '127.0.0.2';
const String equipoB = '127.0.0.3';
const String equipoC = '127.0.0.4';

/// Sobra para cualquier máquina.
const TiemposDeRed holgados = TiemposDeRed(
  busqueda: Duration(seconds: 15),
  entrePreguntas: Duration(milliseconds: 50),
  respiro: Duration(milliseconds: 300),
);

/// Un puerto que recién estaba libre, para la conexión y para la búsqueda.
Future<int> puertoLibre() async {
  while (true) {
    final ServerSocket uno = await ServerSocket.bind(equipoA, 0);
    final int puerto = uno.port;
    await uno.close();
    try {
      (await RawDatagramSocket.bind(equipoA, puerto, reuseAddress: false)).close();
      return puerto;
    } on SocketException {
      continue;
    }
  }
}

/// Cada transporte con su azar.
int _semilla = 0;

TransportePorRedLocal transporte(
  String propia, {
  required int puerto,
  List<String> pregunta = const <String>[],
  TiemposDeRed tiempos = holgados,
  DerivadorDeClave? derivador,
  bool todosSonDeAfuera = false,
  List<RawDatagramSocket>? abiertos,
}) =>
    TransportePorRedLocal(
      derivador: derivador ?? DerivadorFalso(),
      generarAzar: azarDePrueba(_semilla++),
      red: RedDePrueba(propia,
          pregunta: pregunta, todosSonDeAfuera: todosSonDeAfuera, abiertos: abiertos),
      tiempos: tiempos,
      puerto: puerto,
      puertoDeBusqueda: puerto,
    );

CodigoDeEmparejamiento codigo(String texto) => CodigoDeEmparejamiento.deTexto(texto)!;

DireccionDeEquipo direccion(String texto) => DireccionDeEquipo.deTexto(texto)!;

/// Admite todo hasta que se le diga otra cosa, y anota.
class PorteroDePrueba implements PorteroDeLaEspera {
  PorteroDePrueba({this.intentos = 5});

  final int intentos;
  int fallos = 0;
  int aciertos = 0;
  bool sirve = true;
  void Function()? alQuemarse;
  final Completer<CanalSeguro> _canal = Completer<CanalSeguro>();

  Future<CanalSeguro> get canal => _canal.future;
  bool get conecto => _canal.isCompleted;

  @override
  bool get elCodigoSirve => sirve;

  @override
  bool intentoFallido() {
    fallos++;
    if (fallos < intentos) {
      return false;
    }
    sirve = false;
    alQuemarse?.call();
    return true;
  }

  @override
  bool codigoAcertado() {
    if (!sirve) {
      return false;
    }
    aciertos++;
    sirve = false;
    return true;
  }

  @override
  void conectado(CanalSeguro canal) => _canal.complete(canal);
}

/// Alguien en el medio de la conexión.
class Intermediario {
  Intermediario._(this._servidor, this._destino, this._puerto, this.alPasar) {
    _servidor.listen(_unir);
  }

  static Future<Intermediario> abrir(
    String destino,
    int puerto, {
    List<Uint8List> Function(bool haciaElQueEspera, int cual, Uint8List trama)? alPasar,
  }) async =>
      Intermediario._(await ServerSocket.bind(equipoC, 0), destino, puerto,
          alPasar ?? (bool _, int _, Uint8List trama) => <Uint8List>[trama]);

  final ServerSocket _servidor;
  final String _destino;
  final int _puerto;
  List<Uint8List> Function(bool haciaElQueEspera, int cual, Uint8List trama) alPasar;

  /// Todo lo que pasó, en los dos sentidos, tal como iba.
  final BytesBuilder capturado = BytesBuilder();

  final List<Socket> _sockets = <Socket>[];

  /// Con esto en `true` lo que llega se pierde y nadie se entera.
  bool mudo = false;

  DireccionDeEquipo get direccionDelIntermediario =>
      DireccionDeEquipo.deTexto('$equipoC:${_servidor.port}')!;

  Future<void> _unir(Socket delQueConecta) async {
    final Socket haciaElOtro = await Socket.connect(_destino, _puerto);
    _sockets.addAll(<Socket>[delQueConecta, haciaElOtro]);
    _pasar(delQueConecta, haciaElOtro, true);
    _pasar(haciaElOtro, delQueConecta, false);
  }

  void _pasar(Socket desde, Socket hacia, bool haciaElQueEspera) {
    desde.done.ignore();
    Uint8List pendiente = Uint8List(0);
    int cual = 0;
    desde.listen(
      (Uint8List bytes) {
        capturado.add(bytes);
        pendiente = Uint8List.fromList(<int>[...pendiente, ...bytes]);
        while (pendiente.length >= 5) {
          final int fin = 5 + ByteData.sublistView(pendiente).getUint32(1);
          if (pendiente.length < fin) {
            return;
          }
          final Uint8List trama = pendiente.sublist(0, fin);
          pendiente = pendiente.sublist(fin);
          for (final Uint8List sale in alPasar(haciaElQueEspera, cual, trama)) {
            if (!mudo) {
              hacia.add(sale);
            }
          }
          cual++;
        }
      },
      onDone: () {
        if (!mudo) {
          hacia.destroy();
        }
      },
      onError: (Object _) => hacia.destroy(),
    );
  }

  Future<void> cerrar() async {
    for (final Socket socket in _sockets) {
      socket.destroy();
    }
    await _servidor.close();
  }
}
