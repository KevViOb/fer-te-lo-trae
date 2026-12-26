import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/seguridad/alfabeto_sin_confusiones.dart';
import 'package:fertelotrae/nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/seguridad/ventana_de_emparejamiento.dart';

final DateTime _inicio = DateTime.utc(2026, 12, 23, 15);

DateTime _a(Duration cuanto) => _inicio.add(cuanto);

void main() {
  group('el código', () {
    test('cinco bytes conocidos dan un texto conocido', () {
      expect(CodigoDeEmparejamiento.desdeBytes(<int>[0x08, 0x86, 0x42, 0x98, 0xE8]).presentado,
          '1234-5678');
      expect(CodigoDeEmparejamiento.desdeBytes(List<int>.filled(5, 255)).presentado, 'ZZZZ-ZZZZ');
      expect(CodigoDeEmparejamiento.desdeBytes(List<int>.filled(5, 0)).presentado, '0000-0000');
    });

    test('son ocho caracteres del alfabeto sin confusiones, y no se repiten', () {
      final Random azar = Random(7);
      final Set<String> vistos = <String>{};
      for (int i = 0; i < 500; i++) {
        final String texto = CodigoDeEmparejamiento.desdeBytes(
            List<int>.generate(CodigoDeEmparejamiento.bytes, (_) => azar.nextInt(256))).paraDerivar;
        expect(texto, matches(RegExp('^[${AlfabetoSinConfusiones.caracteres}]{8}\$')));
        vistos.add(texto);
      }
      expect(vistos, hasLength(500));
      expect(AlfabetoSinConfusiones.caracteres, isNot(matches(RegExp('[ILOU]'))));
    });

    test('con otra cantidad de bytes falla, y sin decirlos', () {
      expect(
        () => CodigoDeEmparejamiento.desdeBytes(const <int>[201, 202, 203]),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => '$e', 'texto',
            allOf(contains('3'), isNot(contains('201')), isNot(contains('202'))))),
      );
    });

    test('su toString no lo muestra', () {
      final String texto =
          CodigoDeEmparejamiento.desdeBytes(<int>[0x08, 0x86, 0x42, 0x98, 0xE8]).toString();
      expect(texto, isNot(contains('1234')));
      expect(texto, isNot(contains('5678')));
    });
  });

  group('el código escrito a mano', () {
    test('se aceptan minúsculas, espacios, guiones y las letras que se confunden', () {
      for (final String escrito in <String>[
        '1ABC-0DEF',
        '1abc0def',
        ' 1abc 0def ',
        '1a-bc–0d ef',
        'iabc-odef',
        'LABC-ODEF',
      ]) {
        expect(CodigoDeEmparejamiento.deTexto(escrito)?.paraDerivar, '1ABC0DEF',
            reason: 'Se leyó «$escrito»');
      }
    });

    test('con menos o más caracteres, o con uno que no existe, no es un código', () {
      for (final String escrito in <String>[
        '',
        '   ',
        '1ABC-0DE',
        '1ABC-0DEFG',
        'UABC-0DEF',
        '1ABC-0DE!',
        '1ABC-0DEÑ',
      ]) {
        expect(CodigoDeEmparejamiento.deTexto(escrito), isNull, reason: 'Se leyó «$escrito»');
      }
    });

    test('lo que se muestra se lee igual', () {
      final CodigoDeEmparejamiento codigo =
          CodigoDeEmparejamiento.desdeBytes(<int>[1, 77, 200, 9, 255]);
      expect(CodigoDeEmparejamiento.deTexto(codigo.presentado)?.paraDerivar, codigo.paraDerivar);
    });
  });

  group('vence a los cinco minutos justos y sirve una vez', () {
    test('un microsegundo antes sirve, y a los cinco minutos ya no', () {
      final VentanaDeEmparejamiento ventana = VentanaDeEmparejamiento(abiertaEn: _inicio);
      const Duration casi = Duration(minutes: 4, seconds: 59, milliseconds: 999, microseconds: 999);
      expect(ventana.estado(_inicio), EstadoDelCodigo.vigente);
      expect(ventana.estado(_a(casi)), EstadoDelCodigo.vigente);
      expect(ventana.estado(_a(const Duration(minutes: 5))), EstadoDelCodigo.vencido);
      expect(ventana.usar(_a(const Duration(minutes: 5))), isFalse);
      expect(ventana.usar(_a(casi)), isTrue);
    });

    test('lo que queda baja de cinco minutos a cero, y nunca se pasa', () {
      final VentanaDeEmparejamiento ventana = VentanaDeEmparejamiento(abiertaEn: _inicio);
      expect(ventana.queda(_inicio), const Duration(minutes: 5));
      expect(ventana.queda(_a(const Duration(minutes: 2))), const Duration(minutes: 3));
      expect(ventana.queda(_a(const Duration(minutes: 9))), Duration.zero);
      expect(ventana.queda(_a(const Duration(hours: -3))), const Duration(minutes: 5),
          reason: 'Con el reloj del equipo atrasado a mano no se promete más de lo que dura.');
    });

    test('después de usado no sirve otra vez, aunque le quede tiempo', () {
      final VentanaDeEmparejamiento ventana = VentanaDeEmparejamiento(abiertaEn: _inicio);
      expect(ventana.usar(_a(const Duration(minutes: 1))), isTrue);
      expect(ventana.usar(_a(const Duration(minutes: 1))), isFalse);
      expect(ventana.estado(_a(const Duration(minutes: 1))), EstadoDelCodigo.usado);
      expect(ventana.estado(_a(const Duration(minutes: 9))), EstadoDelCodigo.usado);
    });
  });

  group('cinco intentos fallidos queman el código', () {
    test('con cuatro sirve, y con el quinto ni el correcto entra', () {
      final VentanaDeEmparejamiento ventana = VentanaDeEmparejamiento(abiertaEn: _inicio);
      for (int i = 1; i <= 4; i++) {
        expect(ventana.anotarFallo(_inicio), EstadoDelCodigo.vigente, reason: 'Fallo $i');
      }
      expect(ventana.estado(_inicio), EstadoDelCodigo.vigente);
      expect(ventana.anotarFallo(_inicio), EstadoDelCodigo.quemado);
      expect(ventana.estado(_inicio), EstadoDelCodigo.quemado);
      expect(ventana.usar(_inicio), isFalse);
      expect(ventana.estado(_a(const Duration(minutes: 9))), EstadoDelCodigo.quemado);
    });

    test('con cuatro fallos el correcto todavía entra', () {
      final VentanaDeEmparejamiento ventana = VentanaDeEmparejamiento(abiertaEn: _inicio);
      for (int i = 1; i <= 4; i++) {
        ventana.anotarFallo(_inicio);
      }
      expect(ventana.usar(_inicio), isTrue);
    });
  });
}
