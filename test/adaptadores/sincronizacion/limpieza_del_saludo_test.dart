import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:cryptography/helpers.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/saludo.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/tramas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';

import 'red_de_prueba.dart';

/// Lo que fue pasando por la librería.
class _Visto {
  SecretKey? secreto;
  SecretKeyData? entrada;

  /// Los bytes de la entrada, como los guarda la librería.
  dynamic bytesDeLaEntrada;
  SecretKeyData? salida;
}

final _Visto _visto = _Visto();

class _LibreriaMirada extends DelegatingCryptography {
  const _LibreriaMirada();

  @override
  Cryptography get fallback => Cryptography.defaultInstance;

  @override
  Cryptography withRandom(Random random) => fallback.withRandom(random);

  @override
  X25519 x25519() => _CurvaMirada();

  @override
  Hkdf hkdf({required Hmac hmac, required int outputLength}) =>
      _HkdfMirada(DartHkdf(hmac: hmac, outputLength: outputLength));
}

class _CurvaMirada extends X25519 {
  _CurvaMirada() : super.constructor();

  final DartX25519 _deVerdad = DartX25519();

  @override
  Future<SimpleKeyPair> newKeyPairFromSeed(List<int> seed) => _deVerdad.newKeyPairFromSeed(seed);

  @override
  Future<SecretKey> sharedSecretKey({
    required KeyPair keyPair,
    required PublicKey remotePublicKey,
  }) async =>
      _visto.secreto =
          await _deVerdad.sharedSecretKey(keyPair: keyPair, remotePublicKey: remotePublicKey);
}

class _HkdfMirada extends Hkdf {
  const _HkdfMirada(this._deVerdad) : super.constructor();

  final DartHkdf _deVerdad;

  @override
  Hmac get hmac => _deVerdad.hmac;

  @override
  int get outputLength => _deVerdad.outputLength;

  @override
  Future<SecretKeyData> deriveKey({
    required SecretKey secretKey,
    List<int> nonce = const <int>[],
    List<int> info = const <int>[],
  }) async {
    _visto.entrada = await secretKey.extract();
    _visto.bytesDeLaEntrada = _visto.entrada!.bytes;
    return _visto.salida =
        await _deVerdad.deriveKey(secretKey: secretKey, nonce: nonce, info: info);
  }
}

/// Se queda con la misma lista que entregó.
class _DerivadorQueGuarda implements DerivadorDeClave {
  _DerivadorQueGuarda({this.falla = false});

  final bool falla;
  final Uint8List entregado = Uint8List(32)..fillRange(0, 32, 7);

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async =>
      falla ? throw StateError('sin memoria') : entregado;
}

void main() {
  setUpAll(() => Cryptography.instance = const _LibreriaMirada());

  Future<void> saludarCon(DerivadorDeClave derivador) async {
    final Saludo saludo = Saludo(derivador: derivador, generarAzar: azarDePrueba(5));
    final ParEfimero propio = await saludo.nuevoPar();
    final Trama hola = saludo.hola(propio);
    final Trama respuesta = saludo.respuesta(await saludo.nuevoPar());
    await saludo.derivar(
      propio: propio,
      soyElQueConecta: true,
      codigo: CodigoDeEmparejamiento.deTexto('1ABC-0DEF')!,
      hola: hola,
      respuesta: respuesta,
    );
  }

  test('lo derivado del código queda en cero', () async {
    final _DerivadorQueGuarda derivador = _DerivadorQueGuarda();
    await saludarCon(derivador);
    expect(derivador.entregado, everyElement(0));
  });

  test('lo que se le da a HKDF se pisa, y el secreto y lo que devuelve se sueltan', () async {
    await saludarCon(_DerivadorQueGuarda());
    expect(_visto.entrada!.hasBeenDestroyed, isTrue);
    expect(_visto.bytesDeLaEntrada.overwriteWhenDestroyed, isTrue);
    expect(_visto.salida!.hasBeenDestroyed, isTrue);
    expect((_visto.secreto! as SecretKeyData).hasBeenDestroyed, isTrue);
  });

  test('si el derivado falla, el secreto de la conexión se suelta igual', () async {
    await expectLater(saludarCon(_DerivadorQueGuarda(falla: true)), throwsStateError);
    expect((_visto.secreto! as SecretKeyData).hasBeenDestroyed, isTrue);
  });

  test('el derivador de verdad entrega una lista que se puede pisar', () async {
    final List<int> clave = await const DerivadorPbkdf2().derivar(
      contrasena: 'x',
      sal: List<int>.filled(16, 1),
      parametros: const ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 1),
    );
    expect(() => clave.fillRange(0, clave.length, 0), returnsNormally);
    expect(clave, everyElement(0));
  });
}
