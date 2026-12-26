import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../../nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import '../../../nucleo/seguridad/codigo_de_emparejamiento.dart';
import '../../../nucleo/seguridad/credencial.dart';
import 'tramas.dart';

/// Lo que cada lado dice y calcula para probar que tiene el código sin mandarlo.
class Saludo {
  const Saludo({
    required DerivadorDeClave derivador,
    required List<int> Function(int bytes) generarAzar,
  })  : _derivador = derivador,
        _generarAzar = generarAzar;

  final DerivadorDeClave _derivador;
  final List<int> Function(int bytes) _generarAzar;

  /// La de este archivo.
  static const int version = 1;

  /// El costo de probar un código.
  static const ParametrosDeDerivacion refuerzo =
      ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 130000);

  /// Separa este uso de cualquier otro que se le dé a las mismas funciones.
  static final List<int> _etiqueta = utf8.encode('fertelotrae/emparejar/1');

  static const int _largoDeClave = 32;

  /// Los números al azar de cada mensaje hacen que el resumen sea de esta conexión y de ninguna
  /// otra, aunque a alguno de los dos se le repitiera la clave efímera.
  static const int _largoDelAzarDeLaHola = 32;
  static const int _largoDelAzarDeLaRespuesta = 16;

  static const int _largoDeHola = 1 + _largoDeClave + _largoDelAzarDeLaHola;
  static const int _largoDeRespuesta = _largoDeClave + _largoDelAzarDeLaRespuesta;

  /// Cuánto se acepta en cada mensaje.
  static const int maximoDeHola = 256;
  static const int maximoDeLoDemas = 64;

  static final X25519 _curva = X25519();
  static final Sha256 _sha256 = Sha256();
  static final Hmac _hmac = Hmac.sha256();

  /// Una clave para esta conexión y ninguna otra.
  Future<ParEfimero> nuevoPar() async {
    final SimpleKeyPairData par =
        await (await _curva.newKeyPairFromSeed(_generarAzar(_largoDeClave))).extract();
    return ParEfimero._(par);
  }

  Trama hola(ParEfimero propio) => Trama(TipoDeTrama.hola,
      Uint8List.fromList(<int>[version, ...propio.publica, ..._generarAzar(_largoDelAzarDeLaHola)]));

  Trama respuesta(ParEfimero propio) => Trama(TipoDeTrama.respuesta,
      Uint8List.fromList(<int>[...propio.publica, ..._generarAzar(_largoDelAzarDeLaRespuesta)]));

  /// La versión con que saluda el otro, o nulo si [trama] no es un saludo.
  static int? versionDe(Trama trama) =>
      trama.tipo == TipoDeTrama.hola && trama.cuerpo.isNotEmpty ? trama.cuerpo.first : null;

  /// Las claves de esta conexión, que salen iguales de los dos lados si el código es el mismo.
  Future<ClavesDelSaludo> derivar({
    required ParEfimero propio,
    required bool soyElQueConecta,
    required CodigoDeEmparejamiento codigo,
    required Trama hola,
    required Trama respuesta,
  }) async {
    if (hola.tipo != TipoDeTrama.hola ||
        hola.cuerpo.length != _largoDeHola ||
        respuesta.tipo != TipoDeTrama.respuesta ||
        respuesta.cuerpo.length != _largoDeRespuesta) {
      throw const ConexionDescartada();
    }
    final Uint8List ajena = soyElQueConecta
        ? respuesta.cuerpo.sublist(0, _largoDeClave)
        : hola.cuerpo.sublist(1, 1 + _largoDeClave);

    final SecretKeyData secreto;
    try {
      secreto = await _secretoCon(propio, ajena);
    } finally {
      propio._par.destroy();
    }
    final Uint8List resumen = await _resumir(<Trama>[hola, respuesta]);
    final SecretKeyData claves = await _mezclar(secreto, codigo, resumen);
    Uint8List cual(int i) => Uint8List(_largoDeClave)
      ..setRange(0, _largoDeClave, claves.bytes, i * _largoDeClave);
    final ClavesDelSaludo separadas = ClavesDelSaludo._(
      hola: hola,
      respuesta: respuesta,
      paraProbarElQueConecta: cual(0),
      paraProbarElQueEspera: cual(1),
      haciaElQueEspera: cual(2),
      haciaElQueConecta: cual(3),
    );
    claves.destroy();
    return separadas;
  }

  /// Las cuatro claves, todavía juntas.
  Future<SecretKeyData> _mezclar(
      SecretKeyData secreto, CodigoDeEmparejamiento codigo, Uint8List resumen) async {
    final SecretKeyData juntos;
    try {
      final List<int> delCodigo = await _derivador.derivar(
        contrasena: codigo.paraDerivar,
        sal: resumen,
        parametros: refuerzo,
      );

      juntos = SecretKeyData(
          Uint8List(_largoDeClave + delCodigo.length)
            ..setAll(0, secreto.bytes)
            ..setAll(_largoDeClave, delCodigo),
          overwriteWhenDestroyed: true);
      delCodigo.fillRange(0, delCodigo.length, 0);
    } finally {
      secreto.destroy();
    }
    try {
      return await Hkdf(hmac: _hmac, outputLength: 4 * _largoDeClave)
          .deriveKey(secretKey: juntos, nonce: resumen, info: _etiqueta);
    } finally {
      juntos.destroy();
    }
  }

  /// El secreto de X25519.
  static Future<SecretKeyData> _secretoCon(ParEfimero propio, Uint8List ajena) async {
    final SecretKey secreto = await _curva.sharedSecretKey(
      keyPair: propio._par,
      remotePublicKey: SimplePublicKey(ajena, type: KeyPairType.x25519),
    );
    final SecretKeyData extraido = await secreto.extract();
    if (Credencial.coincide(extraido.bytes, Uint8List(_largoDeClave))) {
      throw const ConexionDescartada();
    }
    return extraido;
  }

  static Future<Uint8List> _resumir(List<Trama> tramas) async {
    final Hash resumen = await _sha256.hash(<int>[
      ..._etiqueta,
      for (final Trama trama in tramas) ...trama.bytes,
    ]);
    return Uint8List.fromList(resumen.bytes);
  }

  static Future<Trama> _prueba(TipoDeTrama tipo, Uint8List clave, List<Trama> anteriores) async {
    final Mac prueba = await _hmac.calculateMac(
      await _resumir(anteriores),
      secretKey: SecretKeyData(clave),
    );
    return Trama(tipo, Uint8List.fromList(prueba.bytes));
  }

  /// El mensaje 3.
  Future<Trama> pruebaDelQueConecta(ClavesDelSaludo claves) => _prueba(
        TipoDeTrama.pruebaDelQueConecta,
        claves._paraProbarElQueConecta,
        <Trama>[claves._hola, claves._respuesta],
      );

  /// El mensaje 4, que además cubre la prueba del otro.
  Future<Trama> pruebaDelQueEspera(ClavesDelSaludo claves, Trama pruebaDelQueConecta) => _prueba(
        TipoDeTrama.pruebaDelQueEspera,
        claves._paraProbarElQueEspera,
        <Trama>[claves._hola, claves._respuesta, pruebaDelQueConecta],
      );

  /// Si la que llegó es la que tenía que llegar, sin cortar en la primera diferencia.
  static bool coinciden(Trama esperada, Trama recibida) =>
      esperada.tipo == recibida.tipo && Credencial.coincide(esperada.cuerpo, recibida.cuerpo);
}

/// La clave de una conexión, con su mitad pública.
class ParEfimero {
  ParEfimero._(this._par);

  final SimpleKeyPairData _par;

  List<int> get publica => _par.publicKey.bytes;
}

/// Las cuatro claves que salen del saludo.
class ClavesDelSaludo {
  ClavesDelSaludo._({
    required Trama hola,
    required Trama respuesta,
    required Uint8List paraProbarElQueConecta,
    required Uint8List paraProbarElQueEspera,
    required this.haciaElQueEspera,
    required this.haciaElQueConecta,
  })  : _hola = hola,
        _respuesta = respuesta,
        _paraProbarElQueConecta = paraProbarElQueConecta,
        _paraProbarElQueEspera = paraProbarElQueEspera;

  final Trama _hola;
  final Trama _respuesta;
  final Uint8List _paraProbarElQueConecta;
  final Uint8List _paraProbarElQueEspera;

  /// Con la que cifra el que se conecta.
  final Uint8List haciaElQueEspera;

  /// Con la que cifra el que espera.
  final Uint8List haciaElQueConecta;

  /// Las cuatro, en cero.
  void destruir() {
    for (final Uint8List clave in <Uint8List>[
      _paraProbarElQueConecta,
      _paraProbarElQueEspera,
      haciaElQueEspera,
      haciaElQueConecta,
    ]) {
      clave.fillRange(0, clave.length, 0);
    }
  }
}
