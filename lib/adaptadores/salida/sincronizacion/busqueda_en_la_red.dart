import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../nucleo/seguridad/credencial.dart';
import 'red_local.dart';

/// Los dos mensajes con que los equipos se encuentran.
abstract final class _Mensaje {
  static final List<int> _marca = utf8.encode('FTLT1');
  static const int _esPregunta = 0x50;
  static const int _esRespuesta = 0x52;

  static const int largoDelNumero = 16;

  static Uint8List pregunta(List<int> numero) =>
      Uint8List.fromList(<int>[..._marca, _esPregunta, ...numero]);

  static Uint8List respuesta(List<int> numero, int puerto) => Uint8List.fromList(
      <int>[..._marca, _esRespuesta, ...numero, puerto >> 8, puerto & 0xFF]);

  /// El número de una pregunta, o nulo si [bytes] es cualquier otra cosa.
  static Uint8List? numeroDePregunta(Uint8List bytes) =>
      _es(bytes, _esPregunta, largoDelNumero) ? bytes.sublist(_marca.length + 1) : null;

  /// El puerto de la respuesta a [numero], o nulo si [bytes] es cualquier otra cosa.
  static int? puertoDeRespuesta(Uint8List bytes, List<int> numero) {
    if (!_es(bytes, _esRespuesta, largoDelNumero + 2)) {
      return null;
    }
    final int fin = _marca.length + 1 + largoDelNumero;
    final int puerto = ByteData.sublistView(bytes).getUint16(fin);
    final bool esLaMia = Credencial.coincide(bytes.sublist(_marca.length + 1, fin), numero);
    return esLaMia && puerto > 0 ? puerto : null;
  }

  static bool _es(Uint8List bytes, int que, int largo) =>
      bytes.length == _marca.length + 1 + largo &&
      Credencial.coincide(bytes.sublist(0, _marca.length), _marca) &&
      bytes[_marca.length] == que;
}

/// Contesta «acá hay uno esperando», mientras alguien espera.
class ContestadorDeBusqueda {
  ContestadorDeBusqueda._(this._socket);

  /// Contesta solo a quien está en la red de alguna de las [escuchaEn].
  static Future<ContestadorDeBusqueda?> abrir({
    required RedLocal red,
    required int puerto,
    required int puertoDeConexion,
    required List<InternetAddress> escuchaEn,
    required Duration entrePreguntas,
  }) async {
    final _SocketQueVuelve? socket = await _SocketQueVuelve.abrir(
      red: red,
      direccion: red.dondeSePregunta,
      puerto: puerto,
      difunde: false,
      cada: entrePreguntas,
      atender: (_SocketQueVuelve socket, Datagram llegado) {
        final Uint8List? numero = _Mensaje.numeroDePregunta(llegado.data);
        if (numero != null &&
            red.admite(llegado.address) &&
            red.comparteRed(llegado.address, escuchaEn)) {
          socket.mandar(
              _Mensaje.respuesta(numero, puertoDeConexion), llegado.address, llegado.port);
        }
      },
    );
    return socket == null ? null : ContestadorDeBusqueda._(socket);
  }

  final _SocketQueVuelve _socket;

  void cerrar() => _socket.cerrar();
}

/// Pregunta en la red quién está esperando, hasta que se lo cierra.
class BuscadorDeEquipos {
  BuscadorDeEquipos._(this._red, this._numero);

  /// [direcciones] son las de este equipo.
  static Future<BuscadorDeEquipos> abrir({
    required RedLocal red,
    required List<InternetAddress> direcciones,
    required int puerto,
    required Duration entrePreguntas,
    required List<int> Function(int bytes) generarAzar,
  }) async {
    final BuscadorDeEquipos buscador =
        BuscadorDeEquipos._(red, generarAzar(_Mensaje.largoDelNumero));
    for (final InternetAddress propia in direcciones) {
      for (final InternetAddress destino in red.destinosDesde(propia)) {
        final _SocketQueVuelve? socket = await _SocketQueVuelve.abrir(
          red: red,
          direccion: propia,
          puerto: 0,
          difunde: true,
          cada: entrePreguntas,
          atender: (_, Datagram llegado) => buscador._llego(llegado),
        );

        if (socket != null) {
          buscador._sockets[socket] = destino;
        }
      }
    }
    buscador
      .._preguntar(puerto)
      .._reloj = Timer.periodic(entrePreguntas, (_) => buscador._preguntar(puerto));
    return buscador;
  }

  final RedLocal _red;
  final List<int> _numero;

  /// Uno por cada destino.
  final Map<_SocketQueVuelve, InternetAddress> _sockets = <_SocketQueVuelve, InternetAddress>{};
  late final Timer _reloj;

  /// Un equipo espera en un puerto solo, y aun así se le aceptan dos.
  static const int _puertosPorDireccion = 2;

  /// Los puertos que ya contestó cada dirección.
  final Map<String, Set<int>> _vistos = <String, Set<int>>{};
  final Queue<(InternetAddress, int)> _sinProbar = Queue<(InternetAddress, int)>();
  Completer<void>? _aviso;

  void _preguntar(int puerto) {
    final Uint8List pregunta = _Mensaje.pregunta(_numero);
    _sockets.forEach((_SocketQueVuelve socket, InternetAddress destino) =>
        socket.mandar(pregunta, destino, puerto));
  }

  void _llego(Datagram llegado) {
    final int? puerto = _Mensaje.puertoDeRespuesta(llegado.data, _numero);
    if (puerto == null || !_red.admite(llegado.address)) {
      return;
    }
    final Set<int> puertos = _vistos.putIfAbsent(llegado.address.address, () => <int>{});
    if (puertos.length >= _puertosPorDireccion || !puertos.add(puerto)) {
      return;
    }
    _sinProbar.add((llegado.address, puerto));
    _avisar();
  }

  void _avisar() {
    _aviso?.complete();
    _aviso = null;
  }

  /// El próximo que contestó y todavía no se entregó, o nulo si [limite] se completa antes.
  Future<(InternetAddress, int)?> siguiente({required Future<void> limite}) async {
    if (_sinProbar.isEmpty) {
      final Completer<void> aviso = _aviso ??= Completer<void>();
      await Future.any<void>(<Future<void>>[aviso.future, limite]);
    }
    return _sinProbar.isEmpty ? null : _sinProbar.removeFirst();
  }

  void cerrar() {
    _reloj.cancel();
    for (final _SocketQueVuelve socket in _sockets.keys) {
      socket.cerrar();
    }
    _avisar();
  }
}

/// Un socket de la búsqueda, que se abre de nuevo si el sistema lo cierra.
class _SocketQueVuelve {
  _SocketQueVuelve._(this._red, this._direccion, this._puerto, this._difunde, this._cada, this._atender);

  /// Nulo si no se pudo abrir la primera vez.
  static Future<_SocketQueVuelve?> abrir({
    required RedLocal red,
    required InternetAddress direccion,
    required int puerto,
    required bool difunde,
    required Duration cada,
    required void Function(_SocketQueVuelve, Datagram) atender,
  }) async {
    final _SocketQueVuelve nuevo =
        _SocketQueVuelve._(red, direccion, puerto, difunde, cada, atender);
    return await nuevo._poner() ? nuevo : null;
  }

  final RedLocal _red;
  final InternetAddress _direccion;
  final int _puerto;
  final bool _difunde;
  final Duration _cada;
  final void Function(_SocketQueVuelve, Datagram) _atender;

  /// Nulo mientras está cerrado.
  RawDatagramSocket? _socket;
  Timer? _reapertura;
  bool _terminado = false;

  Future<bool> _poner() async {
    final RawDatagramSocket socket;
    try {
      socket = await _red.abrirBusqueda(_direccion, _puerto);
    } on SocketException {
      return false;
    }
    if (_terminado) {
      socket.close();
      return false;
    }
    socket.broadcastEnabled = _difunde;
    socket.listen(
      (RawSocketEvent evento) {
        final Datagram? llegado = evento == RawSocketEvent.read ? socket.receive() : null;
        if (llegado != null) {
          _atender(this, llegado);
        }
      },

      onError: (Object _) {},
      onDone: () {
        _socket = null;
        _volver();
      },
    );
    _socket = socket;
    return true;
  }

  void _volver() {
    if (_terminado) {
      return;
    }
    _reapertura = Timer(_cada, () async {
      if (!await _poner()) {
        _volver();
      }
    });
  }

  /// Si justo está cerrado no sale.
  void mandar(Uint8List bytes, InternetAddress destino, int puerto) =>
      _socket?.send(bytes, destino, puerto);

  void cerrar() {
    _terminado = true;
    _reapertura?.cancel();
    _socket?.close();
  }
}
