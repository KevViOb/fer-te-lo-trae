import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'tramas.dart';

/// Cifra o descifra un solo sentido del canal, con AES-256-GCM y su propia clave.
class CifradorDeSentido {
  CifradorDeSentido(Uint8List clave)
      : _clave = SecretKeyData(clave, overwriteWhenDestroyed: true);

  /// Lo que el cifrado le agrega a cada mensaje.
  static const int sobrante = 16;

  static const int _largoDelNonce = 12;

  static final DartAesGcm _aes = DartAesGcm.with256bits();

  final SecretKeyData _clave;
  int _cuenta = 0;

  Uint8List _siguienteNonce() {
    final Uint8List nonce = Uint8List(_largoDelNonce);
    ByteData.sublistView(nonce).setUint64(_largoDelNonce - 8, _cuenta);
    _cuenta++;
    return nonce;
  }

  Trama cerrar(List<int> claro) {
    final SecretBox caja = _aes.encryptSync(
      claro,
      secretKeyData: _clave,
      nonce: _siguienteNonce(),
      aad: Trama.encabezado(TipoDeTrama.sobre, claro.length + sobrante),
    );
    return Trama(TipoDeTrama.sobre, caja.concatenation(nonce: false));
  }

  /// Lanza [ConexionDescartada] si [trama] no es exactamente la que seguía.
  Uint8List abrir(Trama trama) {
    final int largo = trama.cuerpo.length - sobrante;
    if (trama.tipo != TipoDeTrama.sobre || largo < 0) {
      throw const ConexionDescartada();
    }
    try {
      return Uint8List.fromList(_aes.decryptSync(
        SecretBox(
          trama.cuerpo.sublist(0, largo),
          nonce: _siguienteNonce(),
          mac: Mac(trama.cuerpo.sublist(largo)),
        ),
        secretKeyData: _clave,
        aad: Trama.encabezado(trama.tipo, trama.cuerpo.length),
      ));
    } on SecretBoxAuthenticationError {
      throw const ConexionDescartada();
    }
  }

  /// Pisa la clave con ceros.
  void destruir() => _clave.destroy();
}
