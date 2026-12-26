import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/sincronizacion/huella_sha256.dart';

String _hex(List<int> bytes) =>
    bytes.map((int byte) => byte.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('da lo que dicen los ejemplos publicados', () {
    const Map<String, String> ejemplos = <String, String>{
      '': 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      'abc': 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq':
          '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
    };
    ejemplos.forEach((String texto, String esperado) {
      expect(_hex(const HuellaSha256().sha256(utf8.encode(texto))), esperado);
    });
  });
}
