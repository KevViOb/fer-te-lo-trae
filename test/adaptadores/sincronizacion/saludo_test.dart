import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/cifrador_de_sentido.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/saludo.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/tramas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';

import '../../aplicacion/dobles.dart';
import 'red_de_prueba.dart';

Uint8List _hex(String texto) => Uint8List.fromList(<int>[
      for (int i = 0; i < texto.length; i += 2) int.parse(texto.substring(i, i + 2), radix: 16),
    ]);

String _aHex(List<int> bytes) =>
    bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> _corrido(int desde, int cuantos) => List<int>.generate(cuantos, (int i) => desde + i);

/// Entrega lo que se le dejó preparado, en orden.
List<int> Function(int) _azarPreparado(List<List<int>> entregas) {
  final Iterator<List<int>> siguiente = entregas.iterator;
  return (int bytes) {
    expect(siguiente.moveNext(), isTrue);
    expect(siguiente.current, hasLength(bytes));
    return siguiente.current;
  };
}

final CodigoDeEmparejamiento _codigo = CodigoDeEmparejamiento.deTexto('1ABC-0DEF')!;

/// Anota con qué sal se le pide derivar.
class _DerivadorQueAnota implements DerivadorDeClave {
  final List<List<int>> sales = <List<int>>[];

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) {
    sales.add(List<int>.of(sal));
    return DerivadorFalso().derivar(contrasena: contrasena, sal: sal, parametros: parametros);
  }
}

/// Un saludo hecho en memoria, con las claves de los dos lados.
class _Hecho {
  _Hecho(this.hola, this.respuesta, this.delQueConecta, this.delQueEspera);

  final Trama hola;
  final Trama respuesta;
  final ClavesDelSaludo delQueConecta;
  final ClavesDelSaludo delQueEspera;
}

Future<_Hecho> _saludar(
  Saludo saludo, {
  CodigoDeEmparejamiento? delOtro,
  Trama Function(Trama)? alPasarHola,
  Trama Function(Trama)? alPasarRespuesta,
}) async {
  Trama igual(Trama t) => t;
  final ParEfimero parA = await saludo.nuevoPar();
  final ParEfimero parB = await saludo.nuevoPar();
  final Trama hola = saludo.hola(parA);
  final Trama respuesta = saludo.respuesta(parB);
  final ClavesDelSaludo a = await saludo.derivar(
    propio: parA,
    soyElQueConecta: true,
    codigo: _codigo,
    hola: hola,
    respuesta: (alPasarRespuesta ?? igual)(respuesta),
  );
  final ClavesDelSaludo b = await saludo.derivar(
    propio: parB,
    soyElQueConecta: false,
    codigo: delOtro ?? _codigo,
    hola: (alPasarHola ?? igual)(hola),
    respuesta: respuesta,
  );
  return _Hecho(hola, respuesta, a, b);
}

Trama _con(Trama trama, int donde) {
  final Uint8List cuerpo = Uint8List.fromList(trama.cuerpo);
  cuerpo[donde] ^= 1;
  return Trama(trama.tipo, cuerpo);
}

void main() {
  final Saludo saludo =
      Saludo(derivador: DerivadorFalso(), generarAzar: azarDePrueba(3));

  group('las funciones de la librería dan los vectores publicados', () {
    test('X25519, RFC 7748 §5.2', () async {
      Future<String> por(String privada, String publica) async {
        final SecretKey secreto = await X25519().sharedSecretKey(
          keyPair: await X25519().newKeyPairFromSeed(_hex(privada)),
          remotePublicKey: SimplePublicKey(_hex(publica), type: KeyPairType.x25519),
        );
        return _aHex(await secreto.extractBytes());
      }

      expect(
          await por('a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4',
              'e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c'),
          'c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552');
      final String nueve = '09${'00' * 31}';
      expect(await por(nueve, nueve),
          '422c8e7a6227d7bca1350b3e2bb7279f7897b87bb6854b783c60e80311ae3079');
    });

    test('HKDF-SHA256, RFC 5869 A.1', () async {
      final SecretKeyData clave = await Hkdf(hmac: Hmac.sha256(), outputLength: 42).deriveKey(
        secretKey: SecretKeyData(List<int>.filled(22, 0x0b)),
        nonce: _corrido(0, 13),
        info: _corrido(0xf0, 10),
      );
      expect(
          _aHex(clave.bytes),
          '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf'
          '34007208d5b887185865');
    });

    test('HMAC-SHA256, RFC 4231 caso 2', () async {
      final Mac mac = await Hmac.sha256().calculateMac(utf8.encode('what do ya want for nothing?'),
          secretKey: SecretKeyData(utf8.encode('Jefe')));
      expect(_aHex(mac.bytes),
          '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843');
    });

    test('PBKDF2-HMAC-SHA256, RFC 7914 §11', () async {
      expect(
        _aHex(await const DerivadorPbkdf2().derivar(
          contrasena: 'passwd',
          sal: utf8.encode('salt'),
          parametros:
              const ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 1),
        )),
        '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc',
      );
    });

    test('AES-256-GCM, caso 16 de la especificación de GCM', () async {
      final SecretBox caja = await AesGcm.with256bits().encrypt(
        _hex('d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a72'
            '1c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39'),
        secretKey: SecretKeyData(
            _hex('feffe9928665731c6d6a8f9467308308feffe9928665731c6d6a8f9467308308')),
        nonce: _hex('cafebabefacedbaddecaf888'),
        aad: _hex('feedfacedeadbeeffeedfacedeadbeefabaddad2'),
      );
      expect(
          _aHex(caja.cipherText),
          '522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa'
          '8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f662');
      expect(_aHex(caja.mac.bytes), '76fc6ece0f4e1768cddf8853bb2d551b');
    });
  });

  test('un saludo entero da lo mismo que el calculado aparte', () async {
    const DerivadorPbkdf2 derivador = DerivadorPbkdf2();
    final Saludo a = Saludo(
      derivador: derivador,
      generarAzar: _azarPreparado(<List<int>>[_corrido(1, 32), _corrido(200, 32)]),
    );
    final Saludo b = Saludo(
      derivador: derivador,
      generarAzar: _azarPreparado(<List<int>>[_corrido(101, 32), _corrido(50, 16)]),
    );
    final ParEfimero parA = await a.nuevoPar();
    final Trama hola = a.hola(parA);
    final Trama respuesta = b.respuesta(await b.nuevoPar());
    expect(
        _aHex(hola.bytes),
        '01000000410107a37cbc142093c8b755dc1b10e86cb426374ad16aa853ed0bdfc0b2b86d1c7c'
        'c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7');
    expect(
        _aHex(respuesta.bytes),
        '02000000305714769d116bf76436ae74bc793d2c30ad1903c59ac5273805c7e2698b410c36'
        '32333435363738393a3b3c3d3e3f4041');

    final ClavesDelSaludo claves = await a.derivar(
        propio: parA, soyElQueConecta: true, codigo: _codigo, hola: hola, respuesta: respuesta);
    final Trama tres = await a.pruebaDelQueConecta(claves);
    expect(_aHex(tres.cuerpo),
        '8076dc4f3d60ac1609c19010d40eecdf144719588aa16b8d4a6446d33dda4799');
    expect(_aHex((await a.pruebaDelQueEspera(claves, tres)).cuerpo),
        '7cc27fbec64c946fccf208724a12bf2f6cbc012bafdefaf7f089a41b30ff8476');
    expect(_aHex(claves.haciaElQueEspera),
        'b502af780faec4799462d0fc1e26b43a503a07a2463b6c85a749d2cd3428c578');
    expect(_aHex(claves.haciaElQueConecta),
        'bf56ca5aa2cc3c0f060d23b8fc02d942cddeae8757845feb69bff1a1cf1dc227');

    final CifradorDeSentido cifrador = CifradorDeSentido(claves.haciaElQueEspera);
    expect(_aHex(cifrador.cerrar(utf8.encode('primero')).cuerpo),
        'aeabc821690edbed11622eaec3ba85982f08220d8da8b7');
    expect(_aHex(cifrador.cerrar(utf8.encode('segundo')).cuerpo),
        'f16ba668460ce54e9dfaddcd88c5ce16df18537ac01c25',
        reason: 'El segundo mensaje va con el segundo nonce.');
  });

  group('las pruebas', () {
    test('con el mismo código los dos llegan a lo mismo', () async {
      final _Hecho h = await _saludar(saludo);
      final Trama tres = await saludo.pruebaDelQueConecta(h.delQueConecta);
      expect(Saludo.coinciden(await saludo.pruebaDelQueConecta(h.delQueEspera), tres), isTrue);
      expect(
          Saludo.coinciden(await saludo.pruebaDelQueEspera(h.delQueConecta, tres),
              await saludo.pruebaDelQueEspera(h.delQueEspera, tres)),
          isTrue);
      expect(h.delQueConecta.haciaElQueEspera, h.delQueEspera.haciaElQueEspera);
      expect(h.delQueConecta.haciaElQueConecta, h.delQueEspera.haciaElQueConecta);
    });

    test('con otro código ninguna coincide', () async {
      final _Hecho h =
          await _saludar(saludo, delOtro: CodigoDeEmparejamiento.deTexto('1ABC-0DEG'));
      final Trama tres = await saludo.pruebaDelQueConecta(h.delQueConecta);
      expect(Saludo.coinciden(await saludo.pruebaDelQueConecta(h.delQueEspera), tres), isFalse);
      expect(
          Saludo.coinciden(await saludo.pruebaDelQueEspera(h.delQueConecta, tres),
              await saludo.pruebaDelQueEspera(h.delQueEspera, tres)),
          isFalse);
    });

    test('la prueba de uno no sirve como la del otro', () async {
      final _Hecho h = await _saludar(saludo);
      final Trama tres = await saludo.pruebaDelQueConecta(h.delQueConecta);
      final Trama cuatro = await saludo.pruebaDelQueEspera(h.delQueConecta, tres);
      expect(tres.cuerpo, isNot(cuatro.cuerpo));
      expect(Saludo.coinciden(cuatro, tres), isFalse);
      expect(Saludo.coinciden(cuatro, Trama(TipoDeTrama.pruebaDelQueEspera, tres.cuerpo)), isFalse);
      expect(Saludo.coinciden(cuatro, Trama(TipoDeTrama.pruebaDelQueConecta, cuatro.cuerpo)), isFalse,
          reason: 'La misma cuenta en el lugar de la otra tampoco.');
    });

    test('tocar un bit de cualquier byte de los dos primeros mensajes las cambia', () async {
      final _Hecho sano = await _saludar(saludo);
      for (int i = 0; i < sano.hola.cuerpo.length; i++) {
        final _Hecho h = await _saludar(saludo, alPasarHola: (Trama t) => _con(t, i));
        expect(
            Saludo.coinciden(await saludo.pruebaDelQueConecta(h.delQueEspera),
                await saludo.pruebaDelQueConecta(h.delQueConecta)),
            isFalse,
            reason: 'Byte $i del primer mensaje');
      }
      for (int i = 0; i < sano.respuesta.cuerpo.length; i++) {
        final _Hecho h = await _saludar(saludo, alPasarRespuesta: (Trama t) => _con(t, i));
        expect(
            Saludo.coinciden(await saludo.pruebaDelQueConecta(h.delQueEspera),
                await saludo.pruebaDelQueConecta(h.delQueConecta)),
            isFalse,
            reason: 'Byte $i del segundo mensaje');
      }
    });

    test('la del que espera también cubre la prueba que recibió', () async {
      final _Hecho h = await _saludar(saludo);
      final Trama tres = await saludo.pruebaDelQueConecta(h.delQueConecta);
      expect(
          Saludo.coinciden(await saludo.pruebaDelQueEspera(h.delQueEspera, tres),
              await saludo.pruebaDelQueEspera(h.delQueEspera, _con(tres, 0))),
          isFalse);
    });

    test('dos conexiones con el mismo código dan claves distintas', () async {
      final Set<String> vistas = <String>{};
      for (int i = 0; i < 3; i++) {
        final _Hecho h = await _saludar(saludo);
        vistas
          ..add(_aHex(h.delQueConecta.haciaElQueEspera))
          ..add(_aHex(h.delQueConecta.haciaElQueConecta));
      }
      expect(vistas, hasLength(6), reason: 'Ni entre conexiones ni entre los dos sentidos.');
    });

    test('un falso que contesta siempre lo mismo no logra que se derive dos veces igual', () async {
      final _DerivadorQueAnota derivador = _DerivadorQueAnota();
      final Saludo quienEscribe = Saludo(derivador: derivador, generarAzar: azarDePrueba(8));
      final Trama deSiempre = saludo.respuesta(await saludo.nuevoPar());
      for (int i = 0; i < 2; i++) {
        final ParEfimero propio = await quienEscribe.nuevoPar();
        await quienEscribe.derivar(
          propio: propio,
          soyElQueConecta: true,
          codigo: _codigo,
          hola: quienEscribe.hola(propio),
          respuesta: deSiempre,
        );
      }
      expect(derivador.sales, hasLength(2));
      expect(derivador.sales.first, isNot(derivador.sales.last));
    });

    test('ninguno de los dos elige solo la sal: cambia con cualquier byte de los dos mensajes',
        () async {
      final _DerivadorQueAnota derivador = _DerivadorQueAnota();
      final Saludo conNota = Saludo(derivador: derivador, generarAzar: azarDePrueba(8));
      final ParEfimero parA = await conNota.nuevoPar();
      final Trama hola = conNota.hola(parA);
      final Trama respuesta = conNota.respuesta(await conNota.nuevoPar());
      Future<void> derivarCon(Trama hola, Trama respuesta) async => conNota.derivar(
            propio: await conNota.nuevoPar(),
            soyElQueConecta: true,
            codigo: _codigo,
            hola: hola,
            respuesta: respuesta,
          );
      await derivarCon(hola, respuesta);
      for (int i = 0; i < hola.cuerpo.length; i++) {
        await derivarCon(_con(hola, i), respuesta);
      }
      for (int i = 0; i < respuesta.cuerpo.length; i++) {
        await derivarCon(hola, _con(respuesta, i));
      }
      expect(derivador.sales.map(_aHex).toSet(),
          hasLength(1 + hola.cuerpo.length + respuesta.cuerpo.length));
    });

    test('una clave pública que deja el secreto en cero se rechaza', () async {
      for (final String publica in <String>[
        '00' * 32,
        '01${'00' * 31}',
        'e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800',
      ]) {
        final ParEfimero propio = await saludo.nuevoPar();
        final Trama respuesta = saludo.respuesta(propio);
        final Trama hola = Trama(TipoDeTrama.hola,
            Uint8List.fromList(<int>[Saludo.version, ..._hex(publica), ...List<int>.filled(32, 5)]));
        await expectLater(
          saludo.derivar(
            propio: propio,
            soyElQueConecta: false,
            codigo: _codigo,
            hola: hola,
            respuesta: respuesta,
          ),
          throwsA(isA<ConexionDescartada>()),
          reason: publica,
        );
      }
    });

    test('un mensaje con otro largo o fuera de lugar se descarta', () async {
      final ParEfimero propio = await saludo.nuevoPar();
      final Trama hola = saludo.hola(propio);
      final Trama respuesta = saludo.respuesta(propio);
      Trama corta(Trama t) => Trama(t.tipo, t.cuerpo.sublist(0, t.cuerpo.length - 1));
      Trama larga(Trama t) => Trama(t.tipo, Uint8List.fromList(<int>[...t.cuerpo, 0]));
      for (final (Trama, Trama) mal in <(Trama, Trama)>[
        (corta(hola), respuesta),
        (larga(hola), respuesta),
        (hola, corta(respuesta)),
        (hola, larga(respuesta)),
        (respuesta, hola),
      ]) {
        await expectLater(
          saludo.derivar(
            propio: propio,
            soyElQueConecta: true,
            codigo: _codigo,
            hola: mal.$1,
            respuesta: mal.$2,
          ),
          throwsA(isA<ConexionDescartada>()),
        );
      }
    });

    test('destruir las claves las deja en cero', () async {
      final _Hecho h = await _saludar(saludo);
      h.delQueConecta.destruir();
      expect(h.delQueConecta.haciaElQueEspera, everyElement(0));
      expect(h.delQueConecta.haciaElQueConecta, everyElement(0));
    });
  });

  group('un sentido del canal', () {
    late CifradorDeSentido manda;
    late CifradorDeSentido recibe;

    setUp(() {
      final Uint8List clave = Uint8List.fromList(_corrido(1, 32));
      manda = CifradorDeSentido(Uint8List.fromList(clave));
      recibe = CifradorDeSentido(Uint8List.fromList(clave));
    });

    test('lo que se cierra se abre, en orden, y el mismo texto nunca sale igual', () {
      final Trama uno = manda.cerrar(<int>[1, 2, 3]);
      final Trama dos = manda.cerrar(<int>[1, 2, 3]);
      final Trama vacio = manda.cerrar(<int>[]);
      expect(uno.cuerpo, isNot(dos.cuerpo));
      expect(recibe.abrir(uno), <int>[1, 2, 3]);
      expect(recibe.abrir(dos), <int>[1, 2, 3]);
      expect(recibe.abrir(vacio), isEmpty);
    });

    test('repetido, salteado, recortado o tocado no se abre', () {
      final Trama uno = manda.cerrar(<int>[1, 2, 3]);
      final Trama dos = manda.cerrar(<int>[4, 5, 6]);
      expect(() => recibe.abrir(dos), throwsA(isA<ConexionDescartada>()), reason: 'Salteado');

      CifradorDeSentido otro() => CifradorDeSentido(Uint8List.fromList(_corrido(1, 32)));
      final CifradorDeSentido conUno = otro()..abrir(uno);
      expect(() => conUno.abrir(uno), throwsA(isA<ConexionDescartada>()), reason: 'Repetido');
      for (int i = 0; i < uno.cuerpo.length; i++) {
        expect(() => otro().abrir(_con(uno, i)), throwsA(isA<ConexionDescartada>()),
            reason: 'Tocado en el byte $i');
        expect(() => otro().abrir(Trama(uno.tipo, uno.cuerpo.sublist(0, i))),
            throwsA(isA<ConexionDescartada>()),
            reason: 'Recortado a $i');
      }
    });

    test('con la clave destruida no se cifra más', () {
      manda.destruir();
      expect(() => manda.cerrar(<int>[1]), throwsA(isA<StateError>()));
    });
  });
}
