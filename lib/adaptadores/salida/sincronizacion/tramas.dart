import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Qué es cada mensaje.
enum TipoDeTrama {
  hola(1),

  respuesta(2),

  pruebaDelQueConecta(3),

  pruebaDelQueEspera(4),

  sobre(5),

  /// Por qué el que espera no sigue.
  rechazo(6);

  const TipoDeTrama(this.numero);

  final int numero;

  static TipoDeTrama? deNumero(int numero) {
    for (final TipoDeTrama tipo in values) {
      if (tipo.numero == numero) {
        return tipo;
      }
    }
    return null;
  }
}

/// Un mensaje con su encabezado.
class Trama {
  Trama(this.tipo, this.cuerpo);

  static const int largoDelEncabezado = 5;

  final TipoDeTrama tipo;
  final Uint8List cuerpo;

  static Uint8List encabezado(TipoDeTrama tipo, int largo) {
    final Uint8List bytes = Uint8List(largoDelEncabezado);
    bytes[0] = tipo.numero;
    ByteData.sublistView(bytes).setUint32(1, largo);
    return bytes;
  }

  /// Tal como viaja, que es también lo que entra en el resumen del saludo.
  Uint8List get bytes => Uint8List.fromList(<int>[...encabezado(tipo, cuerpo.length), ...cuerpo]);
}

/// Esta conexión no sirve.
final class ConexionDescartada implements Exception {
  const ConexionDescartada();
}

/// Un socket que habla en [Trama]s, con largo y tiempo máximos.
class ConexionDeTramas {
  ConexionDeTramas(this._socket) {
    _entrada = _socket.listen(_llego, onError: (Object _) => _seTermino(), onDone: _seTermino);
    _entrada.pause();

    unawaited(_socket.done.then<void>((Object? _) {}, onError: (Object _) => cerrar()));
  }

  final Socket _socket;
  late final StreamSubscription<Uint8List> _entrada;
  final Completer<void> _fin = Completer<void>();

  Uint8List _pendiente = Uint8List(0);
  Completer<Trama>? _lectura;
  Timer? _plazo;
  int _maximo = 0;
  bool _noLlegaMas = false;
  Future<void> _ultimoEnvio = Future<void>.value();

  bool get cerrada => _fin.isCompleted;

  /// Se completa cuando la conexión deja de servir.
  Future<void> get fin => _fin.future;

  /// La próxima trama.
  Future<Trama> leer({required int maximo, required Duration plazo}) {
    if (cerrada) {
      return Future<Trama>.error(const ConexionDescartada());
    }
    final Completer<Trama> lectura = Completer<Trama>();
    _lectura = lectura;
    _maximo = maximo;
    _plazo = Timer(plazo, cerrar);
    if (!_armar()) {
      _entrada.resume();
    }
    return lectura.future;
  }

  void _llego(Uint8List bytes) {
    _pendiente = Uint8List.fromList(<int>[..._pendiente, ...bytes]);
    _armar();
  }

  void _seTermino() {
    _noLlegaMas = true;
    _armar();
  }

  /// Entrega la trama pendiente si ya está entera.
  bool _armar() {
    final Completer<Trama>? lectura = _lectura;
    if (lectura == null) {
      return true;
    }
    if (_pendiente.length >= Trama.largoDelEncabezado) {
      final TipoDeTrama? tipo = TipoDeTrama.deNumero(_pendiente[0]);
      final int fin =
          Trama.largoDelEncabezado + ByteData.sublistView(_pendiente).getUint32(1);
      if (tipo == null || fin > Trama.largoDelEncabezado + _maximo) {
        cerrar();
        return true;
      }
      if (_pendiente.length >= fin) {
        final Trama trama = Trama(tipo, _pendiente.sublist(Trama.largoDelEncabezado, fin));
        _pendiente = _pendiente.sublist(fin);
        _terminarLectura();
        if (!_entrada.isPaused) {
          _entrada.pause();
        }
        lectura.complete(trama);
        return true;
      }
    }
    if (_noLlegaMas) {
      cerrar();
      return true;
    }
    return false;
  }

  void _terminarLectura() {
    _plazo?.cancel();
    _plazo = null;
    _lectura = null;
  }

  /// Manda [trama], después de las que se pidieron antes.
  Future<void> enviar(Trama trama) {
    final Future<void> envio = _ultimoEnvio.then((_) => _escribir(trama));
    _ultimoEnvio = envio.catchError((Object _) {});
    return envio;
  }

  Future<void> _escribir(Trama trama) async {
    if (cerrada) {
      throw const ConexionDescartada();
    }
    try {
      _socket.add(trama.bytes);

      await Future.any<void>(<Future<void>>[_socket.flush(), _fin.future]);
    } on SocketException {
      cerrar();
    }
    if (cerrada) {
      throw const ConexionDescartada();
    }
  }

  /// Manda [trama] y cierra, a más tardar en [plazo].
  Future<void> despedir(Trama trama, {required Duration plazo}) async {
    final Timer limite = Timer(plazo, cerrar);
    try {
      await enviar(trama);

      await Future.any<void>(<Future<void>>[_socket.close(), _fin.future]);
    } on ConexionDescartada {
      // Un fallo acá no cambia el resultado.
    } on SocketException {
      // Un fallo acá no cambia el resultado.
    }
    limite.cancel();
    cerrar();
  }

  /// Corta la conexión y termina la lectura que hubiera.
  void cerrar() {
    if (cerrada) {
      return;
    }
    _fin.complete();
    final Completer<Trama>? lectura = _lectura;
    _terminarLectura();
    _pendiente = Uint8List(0);
    unawaited(_entrada.cancel());
    _socket.destroy();
    lectura?.completeError(const ConexionDescartada());
  }
}
