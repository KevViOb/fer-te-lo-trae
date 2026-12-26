import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import '../../../nucleo/aplicacion/puertos/salida/cierre_de_respaldo.dart';
import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import '../../../nucleo/seguridad/credencial.dart';
import '../persistencia/esquema.dart';
import '../seguridad/derivador_pbkdf2.dart';
import 'contenido_en_bytes.dart';

typedef _Limites = ({int minimoDeIteraciones, int archivo, int descomprimido, int listas});

/// El archivo que sale del equipo.
class CierreCifrado implements CierreDeRespaldo {
  const CierreCifrado({
    required List<int> Function(int bytes) generarAzar,
    int iteraciones = iteracionesVigentes,
    int minimoDeIteraciones = 130000,
    int topeDelArchivo = topeDeBytes,
    int topeDescomprimido = topeDeBytes,
    int topeDeListas = topeDeFilas,
    DerivadorDeClave derivador = derivadorVigente,
  })  : _generarAzar = generarAzar,
        _iteraciones = iteraciones,
        _minimoDeIteraciones = minimoDeIteraciones,
        _topeDelArchivo = topeDelArchivo,
        _topeDescomprimido = topeDescomprimido,
        _topeDeListas = topeDeListas,
        _derivador = derivador;

  /// Más que al entrar.
  static const int iteracionesVigentes = 600000;

  /// Siempre deriva en otro hilo.
  static const DerivadorPbkdf2 derivadorVigente = DerivadorPbkdf2(sinPausas: true);

  /// Un número ajeno enorme congelaría el equipo.
  static const int maximoDeIteraciones = 2000000;

  /// Un archivo preparado, de pocos kilobytes, puede llenar la memoria del teléfono.
  static const int topeDeBytes = 32 << 20;

  /// El mismo de la sincronización.
  static const int topeDeFilas = 500000;

  /// Cómo se llama el hilo que cifra; el que reabre es otro.
  static const String hiloDelCierre = 'cierre del respaldo';

  static const List<int> _firma = <int>[0x46, 0x54, 0x4C, 0x52];
  static const int _formato = 1;
  static const int _largoDeSal = 16;
  static const int _largoDelNonce = 12;
  static const int _largoDeCabecera = 11 + _largoDeSal + _largoDelNonce;
  static const int _largoDeMarca = 16;
  static const int _largoDeHuella = 32;

  final List<int> Function(int bytes) _generarAzar;
  final int _iteraciones;
  final int _minimoDeIteraciones;
  final int _topeDelArchivo;
  final int _topeDescomprimido;
  final int _topeDeListas;
  final DerivadorDeClave _derivador;

  _Limites get _limites => (
        minimoDeIteraciones: _minimoDeIteraciones,
        archivo: _topeDelArchivo,
        descomprimido: _topeDescomprimido,
        listas: _topeDeListas,
      );

  @override
  Future<RespaldoCerrado> cerrar(ContenidoDeRespaldo contenido, String contrasena) {
    if (contenido.conAcceso) {
      throw ArgumentError('Lo que sale del equipo no lleva los usuarios.');
    }
    final BytesBuilder cabecera = BytesBuilder()
      ..add(_firma)
      ..addByte(_formato)
      ..add((ByteData(6)
            ..setUint16(0, contenido.esquema)
            ..setUint32(2, _iteraciones))
          .buffer
          .asUint8List())
      ..add(_generarAzar(_largoDeSal))
      ..add(_generarAzar(_largoDelNonce));
    return _cerrarAparte(contenido, contrasena, cabecera.takeBytes(), _derivador, _limites);
  }

  @override
  Future<ContenidoDeRespaldo> abrir(Uint8List archivo, String contrasena) =>
      _abrirAparte(archivo, contrasena, _derivador, _limites);

  static Future<RespaldoCerrado> _cerrarAparte(
    ContenidoDeRespaldo contenido,
    String contrasena,
    Uint8List cabecera,
    DerivadorDeClave derivador,
    _Limites limites,
  ) async {
    final Uint8List comprimido = await _comprimirAparte(contenido, limites);
    return _cerrarYReabrirAparte(comprimido, contrasena, cabecera, derivador, limites);
  }

  static Future<Uint8List> _comprimirAparte(ContenidoDeRespaldo contenido, _Limites limites) =>
      Isolate.run(() => ContenidoEnBytes.comprimir(contenido,
          tope: limites.descomprimido, topeDeListas: limites.listas));

  static Future<RespaldoCerrado> _cerrarYReabrirAparte(
    Uint8List comprimido,
    String contrasena,
    Uint8List cabecera,
    DerivadorDeClave derivador,
    _Limites limites,
  ) =>
      Isolate.run(() => _cerrarYReabrir(comprimido, contrasena, cabecera, derivador, limites));

  static Future<Uint8List> _cifrarAparte(
    Uint8List comprimido,
    String contrasena,
    Uint8List cabecera,
    DerivadorDeClave derivador,
  ) =>
      Isolate.run(() => _cifrar(comprimido, contrasena, cabecera, derivador),
          debugName: hiloDelCierre);

  static Future<ContenidoDeRespaldo> _abrirAparte(
    Uint8List archivo,
    String contrasena,
    DerivadorDeClave derivador,
    _Limites limites,
  ) =>
      Isolate.run(() => _abrir(archivo, contrasena, derivador, limites));

  static Future<RespaldoCerrado> _cerrarYReabrir(
    Uint8List comprimido,
    String contrasena,
    Uint8List cabecera,
    DerivadorDeClave derivador,
    _Limites limites,
  ) async {
    final List<Object> listos = await Future.wait<Object>(
      <Future<Object>>[
        _cifrarAparte(comprimido, contrasena, cabecera, derivador),
        _clave(contrasena, cabecera, derivador),
      ],
      cleanUp: (Object uno) {
        if (uno is SecretKeyData) {
          uno.destroy();
        }
      },
    );
    final Uint8List archivo = listos.first as Uint8List;
    final SecretKeyData clave = listos.last as SecretKeyData;
    try {
      if (!Credencial.coincide(_mirar(archivo, limites), cabecera)) {
        throw const RespaldoDanado();
      }
      return (archivo: archivo, leido: _leer(archivo, clave, limites));
    } on RespaldoRechazado {
      throw const RespaldoSinComprobar();
    } finally {
      clave.destroy();
    }
  }

  static Future<Uint8List> _cifrar(
    Uint8List comprimido,
    String contrasena,
    Uint8List cabecera,
    DerivadorDeClave derivador,
  ) async {
    final SecretKeyData clave = await _clave(contrasena, cabecera, derivador);
    final SecretBox caja;
    try {
      caja = DartAesGcm.with256bits().encryptSync(
        comprimido,
        secretKeyData: clave,
        nonce: _nonce(cabecera),
        aad: cabecera,
      );
    } finally {
      clave.destroy();
    }
    final BytesBuilder archivo = BytesBuilder(copy: false)
      ..add(cabecera)
      ..add(caja.cipherText)
      ..add(caja.mac.bytes);
    final Uint8List hasta = archivo.toBytes();
    return (BytesBuilder(copy: false)
          ..add(hasta)
          ..add(_huella(hasta)))
        .takeBytes();
  }

  static Future<ContenidoDeRespaldo> _abrir(
    Uint8List archivo,
    String contrasena,
    DerivadorDeClave derivador,
    _Limites limites,
  ) async {
    final Uint8List cabecera = _mirar(archivo, limites);
    return _leer(archivo, await _clave(contrasena, cabecera, derivador), limites);
  }

  /// Lo que se sabe sin la clave.
  static Uint8List _mirar(Uint8List archivo, _Limites limites) {
    for (int i = 0; i < _firma.length && i < archivo.length; i++) {
      if (archivo[i] != _firma[i]) {
        throw const NoEsUnRespaldo();
      }
    }
    if (archivo.length > limites.archivo) {
      throw const RespaldoDemasiadoGrande();
    }
    final int fin = archivo.length - _largoDeHuella;
    if (fin <= _firma.length ||
        !Credencial.coincide(
          _huella(Uint8List.sublistView(archivo, 0, fin)),
          Uint8List.sublistView(archivo, fin),
        )) {
      throw const RespaldoDanado();
    }

    if (archivo[_firma.length] > _formato) {
      throw const RespaldoMasNuevo();
    }
    if (archivo[_firma.length] != _formato || fin < _largoDeCabecera + _largoDeMarca) {
      throw const RespaldoDanado();
    }
    final Uint8List cabecera = Uint8List.sublistView(archivo, 0, _largoDeCabecera);
    final int esquema = _esquemaDe(cabecera);
    if (esquema > Esquema.version) {
      throw const RespaldoMasNuevo();
    }
    final int iteraciones = _iteracionesDe(cabecera);
    if (iteraciones < limites.minimoDeIteraciones || iteraciones > maximoDeIteraciones) {
      throw const RespaldoDanado();
    }
    return cabecera;
  }

  /// Lo que hay adentro.
  static ContenidoDeRespaldo _leer(Uint8List archivo, SecretKeyData clave, _Limites limites) {
    final int fin = archivo.length - _largoDeHuella;
    final Uint8List cabecera = Uint8List.sublistView(archivo, 0, _largoDeCabecera);
    final Uint8List comprimido;
    try {
      final List<int> claro = DartAesGcm.with256bits().decryptSync(
        SecretBox(
          Uint8List.sublistView(archivo, _largoDeCabecera, fin - _largoDeMarca),
          nonce: _nonce(cabecera),
          mac: Mac(Uint8List.sublistView(archivo, fin - _largoDeMarca, fin)),
        ),
        secretKeyData: clave,
        aad: cabecera,
      );
      comprimido = claro is Uint8List ? claro : Uint8List.fromList(claro);
    } on SecretBoxAuthenticationError {
      throw const ContrasenaDeOtroRespaldo();
    } finally {
      clave.destroy();
    }

    final ContenidoDeRespaldo contenido = ContenidoEnBytes.descomprimir(comprimido,
        tope: limites.descomprimido, topeDeListas: limites.listas);

    if (contenido.esquema != _esquemaDe(cabecera) || contenido.conAcceso) {
      throw const RespaldoDanado();
    }
    return contenido;
  }

  static int _esquemaDe(Uint8List cabecera) => ByteData.sublistView(cabecera).getUint16(5);

  static int _iteracionesDe(Uint8List cabecera) => ByteData.sublistView(cabecera).getUint32(7);

  static Uint8List _nonce(Uint8List cabecera) =>
      Uint8List.sublistView(cabecera, _largoDeCabecera - _largoDelNonce);

  static Future<SecretKeyData> _clave(
          String contrasena, Uint8List cabecera, DerivadorDeClave derivador) async =>
      SecretKeyData(
        await derivador.derivar(
          contrasena: contrasena,
          sal: Uint8List.sublistView(cabecera, 11, 11 + _largoDeSal),
          parametros: ParametrosDeDerivacion(
            algoritmo: 'pbkdf2-hmac-sha256',
            iteraciones: _iteracionesDe(cabecera),
          ),
        ),
        overwriteWhenDestroyed: true,
      );

  static List<int> _huella(Uint8List bytes) => const DartSha256().hashSync(bytes).bytes;
}
