import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';

/// Bajo a propósito.
const ParametrosDeDerivacion _rapidos =
    ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 1000);

/// Anota cada vez que se le pide un PBKDF2.
class _LibreriaVigilada extends DartCryptography {
  int pedidos = 0;

  @override
  Pbkdf2 pbkdf2({required MacAlgorithm macAlgorithm, required int iterations, required int bits}) {
    pedidos++;
    return super.pbkdf2(macAlgorithm: macAlgorithm, iterations: iterations, bits: bits);
  }
}

void main() {
  const DerivadorPbkdf2 derivador = DerivadorPbkdf2();
  const List<int> sal = <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];

  test('la misma contraseña con la misma sal da siempre lo mismo', () async {
    final List<int> a = await derivador.derivar(
        contrasena: 'la de Rafael', sal: sal, parametros: _rapidos);
    final List<int> b = await derivador.derivar(
        contrasena: 'la de Rafael', sal: sal, parametros: _rapidos);

    expect(Credencial.coincide(a, b), isTrue);
  });

  test('la clave derivada mide 256 bits', () async {
    final List<int> clave = await derivador.derivar(
        contrasena: 'x', sal: sal, parametros: _rapidos);

    expect(clave.length, PoliticaContrasena.bitsDeClave ~/ 8);
  });

  test('contraseñas distintas dan claves distintas', () async {
    final List<int> a = await derivador.derivar(
        contrasena: 'la de Rafael', sal: sal, parametros: _rapidos);
    final List<int> b = await derivador.derivar(
        contrasena: 'la de Gabriela', sal: sal, parametros: _rapidos);

    expect(Credencial.coincide(a, b), isFalse);
  });

  test('la misma contraseña con distinta sal da claves distintas', () async {
    final List<int> a = await derivador.derivar(
        contrasena: 'la misma', sal: sal, parametros: _rapidos);
    final List<int> b = await derivador.derivar(
        contrasena: 'la misma',
        sal: List<int>.filled(16, 42),
        parametros: _rapidos);

    expect(Credencial.coincide(a, b), isFalse,
        reason: 'Sin sal por contraseña, dos personas con la misma clave tendrían el mismo '
            'hash y una tabla precalculada serviría contra las dos.');
  });

  test('cambiar las iteraciones cambia el resultado', () async {
    const ParametrosDeDerivacion masIteraciones =
        ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 2000);

    final List<int> a = await derivador.derivar(
        contrasena: 'x', sal: sal, parametros: _rapidos);
    final List<int> b = await derivador.derivar(
        contrasena: 'x', sal: sal, parametros: masIteraciones);

    expect(Credencial.coincide(a, b), isFalse,
        reason: 'Por eso hay que verificar con los parámetros guardados y no con los '
            'vigentes: si no, nadie entraría después de un cambio.');
  });

  test('una credencial vieja se sigue pudiendo verificar', () async {
    const ParametrosDeDerivacion viejos =
        ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 1500);

    final Credencial guardada = Credencial(
      parametros: viejos,
      sal: sal,
      hash: await derivador.derivar(
          contrasena: 'la de Rafael', sal: sal, parametros: viejos),
    );

    final List<int> alVerificar = await derivador.derivar(
      contrasena: 'la de Rafael',
      sal: guardada.sal,
      parametros: guardada.parametros,
    );

    expect(Credencial.coincide(alVerificar, guardada.hash), isTrue);
  });

  group('sin las pausas de la librería', () {
    const DerivadorPbkdf2 deCorrido = DerivadorPbkdf2(sinPausas: true);

    /// Con iteraciones de sobra para dos pausas.
    const ParametrosDeDerivacion largas =
        ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 4500);

    test('la clave es la misma', () async {
      for (final (String contrasena, ParametrosDeDerivacion parametros)
          in <(String, ParametrosDeDerivacion)>[
        ('Zapatos de Niño 1', largas),
        ('', _rapidos),
      ]) {
        expect(
          await deCorrido.derivar(contrasena: contrasena, sal: sal, parametros: parametros),
          await derivador.derivar(contrasena: contrasena, sal: sal, parametros: parametros),
        );
      }
    });

    test('y es la publicada: RFC 7914 §11', () async {
      for (final (String contrasena, String conSal, int iteraciones, String clave)
          in <(String, String, int, String)>[
        ('passwd', 'salt', 1, '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc'),
        ('Password', 'NaCl', 80000,
            '4ddcd8f60b98be21830cee5ef22701f9641a4418d04c0414aeff08876b34ab56'),
      ]) {
        final List<int> derivada = await deCorrido.derivar(
          contrasena: contrasena,
          sal: utf8.encode(conSal),
          parametros: ParametrosDeDerivacion(
              algoritmo: 'pbkdf2-hmac-sha256', iteraciones: iteraciones),
        );
        expect(derivada.map((int b) => b.toRadixString(16).padLeft(2, '0')).join(), clave);
      }
    });

    test('solo se quitan pidiéndolo; si no, sale por la librería como siempre', () async {
      final Cryptography deSiempre = Cryptography.instance;
      addTearDown(() => Cryptography.instance = deSiempre);

      Future<(int, int)> pedidosYPausas(DerivadorPbkdf2 cual) async {
        final _LibreriaVigilada libreria = _LibreriaVigilada();
        Cryptography.instance = libreria;
        int pausas = 0;
        await runZoned(
          () => cual.derivar(contrasena: 'x', sal: sal, parametros: largas),
          zoneSpecification: ZoneSpecification(
            createTimer: (_, ZoneDelegate padre, Zone zona, Duration cuanto, void Function() que) {
              pausas++;
              return padre.createTimer(zona, cuanto, que);
            },
          ),
        );
        return (libreria.pedidos, pausas);
      }

      expect(await pedidosYPausas(const DerivadorPbkdf2()), (1, 2));
      expect(await pedidosYPausas(deCorrido), (0, 0));
    });
  });

  test('un algoritmo que este adaptador no implementa falla ruidosamente', () async {
    const ParametrosDeDerivacion otro =
        ParametrosDeDerivacion(algoritmo: 'argon2id', iteraciones: 3);

    expect(
      () => derivador.derivar(contrasena: 'x', sal: sal, parametros: otro),
      throwsA(isA<ArgumentError>()),
      reason: 'Derivar con PBKDF2 una credencial marcada como Argon2id produciría un hash '
          'que nunca coincide, y el usuario vería «contraseña incorrecta» para siempre.',
    );
  });
}
