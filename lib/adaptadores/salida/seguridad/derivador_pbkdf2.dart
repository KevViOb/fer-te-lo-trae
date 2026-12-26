import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import '../../../nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import '../../../nucleo/seguridad/credencial.dart';
import '../../../nucleo/seguridad/politica_contrasena.dart';

class DerivadorPbkdf2 implements DerivadorDeClave {
  const DerivadorPbkdf2({this.sinPausas = false});

  /// La librería se detiene cada tanto para no congelar la pantalla.
  final bool sinPausas;

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    if (parametros.algoritmo != 'pbkdf2-hmac-sha256') {
      throw ArgumentError.value(
        parametros.algoritmo,
        'parametros.algoritmo',
        'Este adaptador solo deriva con PBKDF2-HMAC-SHA256. Una credencial guardada con '
            'otro algoritmo necesita su propio adaptador, no una conversión silenciosa.',
      );
    }

    final Pbkdf2 pbkdf2 = sinPausas
        ? DartPbkdf2(
            macAlgorithm: Hmac.sha256(),
            iterations: parametros.iteraciones,
            bits: PoliticaContrasena.bitsDeClave,
            pauseFrequency: 0,
          )
        : Pbkdf2(
            macAlgorithm: Hmac.sha256(),
            iterations: parametros.iteraciones,
            bits: PoliticaContrasena.bitsDeClave,
          );

    final SecretKey clave = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(contrasena)),
      nonce: sal,
    );

    final Uint8List propia = Uint8List.fromList(await clave.extractBytes());
    clave.destroy();
    return propia;
  }
}
