import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/seguridad/contrasena_de_recuperacion.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

const List<int> _bytesConocidos = <int>[0, 1, 2, 3, 4, 5, 6, 7, 8, 9];
const String _textoConocido = '000G-40R4-0M30-E209';

Usuario _llamado(String nombre) => Usuario(
      id: PersonaDelNegocio.propietario.id,
      nombre: nombre,
      rol: Rol.propietario,
      credencial: const Credencial(
        parametros: PoliticaContrasena.vigentes,
        sal: <int>[1],
        hash: <int>[1],
      ),
    );

void main() {
  group('PersonaDelNegocio', () {
    test('son exactamente tres, cada una con su rol', () {
      expect(
        <String, Rol>{for (final PersonaDelNegocio p in PersonaDelNegocio.values) p.name: p.rol},
        <String, Rol>{
          'propietario': Rol.propietario,
          'colaboradora': Rol.colaboradora,
          'soporte': Rol.soporte,
        },
      );
    });

    test('sus identificadores no cambian nunca', () {
      expect(PersonaDelNegocio.propietario.id, 'f5bf3832-7da6-41d8-a1f0-82101f851a73');
      expect(PersonaDelNegocio.colaboradora.id, 'e73a7c3a-1c40-4010-a036-59897f231b5f');
      expect(PersonaDelNegocio.soporte.id, '4b107e9b-06df-4709-bdf3-4c5b9dbb9c08');
    });

    test('son UUID válidos y distintos', () {
      final RegExp uuidV4 =
          RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
      for (final PersonaDelNegocio p in PersonaDelNegocio.values) {
        expect(uuidV4.hasMatch(p.id), isTrue, reason: 'El de ${p.name} no es un UUID v4');
      }
      expect(PersonaDelNegocio.values.map((PersonaDelNegocio p) => p.id).toSet(), hasLength(3));
    });
  });

  group('el mínimo de una contraseña nueva', () {
    test('siete caracteres no alcanzan y ocho sí', () {
      expect(PoliticaContrasena.largoMinimo, 8);
      expect(PoliticaContrasena.alcanzaElMinimo('1234567'), isFalse);
      expect(PoliticaContrasena.alcanzaElMinimo('12345678'), isTrue);
      expect(PoliticaContrasena.alcanzaElMinimo(''), isFalse);
    });

    test('no se recorta: los espacios de los extremos cuentan', () {
      expect(PoliticaContrasena.alcanzaElMinimo(' 123456 '), isTrue);
    });

    test('se cuentan caracteres y no unidades de UTF-16', () {
      expect('😀😀😀😀'.length, 8, reason: 'Es lo que haría pasar a cuatro emojis por ocho.');
      expect(PoliticaContrasena.alcanzaElMinimo('😀😀😀😀'), isFalse);
      expect(PoliticaContrasena.alcanzaElMinimo('contraseña'), isTrue);
    });
  });

  group('la contraseña de recuperación', () {
    test('diez bytes conocidos dan un texto conocido', () {
      expect(ContrasenaDeRecuperacion.desdeBytes(_bytesConocidos).presentada, _textoConocido);
      expect(
        ContrasenaDeRecuperacion.desdeBytes(List<int>.filled(10, 255)).presentada,
        'ZZZZ-ZZZZ-ZZZZ-ZZZZ',
      );
    });

    test('cambiar cualquiera de los diez bytes cambia el texto', () {
      final Set<String> textos = <String>{_textoConocido};
      for (int i = 0; i < _bytesConocidos.length; i++) {
        final List<int> otros = _bytesConocidos.toList()..[i] ^= 1;
        textos.add(ContrasenaDeRecuperacion.desdeBytes(otros).presentada);
      }
      expect(textos, hasLength(11), reason: 'Algún byte no llegó al texto: serían menos bits.');
    });

    test('son dieciséis caracteres del alfabeto, en cuatro grupos', () {
      for (int semilla = 0; semilla < 64; semilla++) {
        final String texto = ContrasenaDeRecuperacion.desdeBytes(
          List<int>.generate(10, (int i) => (semilla * 37 + i * 91) % 256),
        ).presentada;
        expect(texto, matches(RegExp(r'^([0-9A-HJKMNP-TV-Z]{4}-){3}[0-9A-HJKMNP-TV-Z]{4}$')));
      }
    });

    test('con otra cantidad de bytes falla, y sin decirlos', () {
      expect(
        () => ContrasenaDeRecuperacion.desdeBytes(const <int>[201, 202, 203]),
        throwsA(
          isA<ArgumentError>().having((ArgumentError e) => '$e', 'texto', isNot(contains('201'))),
        ),
      );
    });

    test('se lee en minúsculas, con espacios, sin guiones y con O, I o L', () {
      const String normal = '000G40R40M30E209';
      for (final String escrita in <String>[
        _textoConocido,
        _textoConocido.toLowerCase(),
        '000g40r40m30e209',
        '  000G 40R4  0M30 E209 ',
        'OOOG-4OR4-oM3o-E2O9',
        '000G—40R4–0M30−E209',
      ]) {
        expect(ContrasenaDeRecuperacion.normalizar(escrita), normal, reason: 'Se leyó «$escrita»');
      }
      expect(ContrasenaDeRecuperacion.normalizar('iIlL'), '1111');
    });

    test('lo que se deriva es lo mismo que se obtiene al leer lo mostrado', () {
      final ContrasenaDeRecuperacion c = ContrasenaDeRecuperacion.desdeBytes(_bytesConocidos);
      expect(c.paraDerivar, '000G40R40M30E209');
      expect(ContrasenaDeRecuperacion.normalizar(c.presentada), c.paraDerivar);
    });

    test('el último grupo se reconoce con la misma tolerancia, y ningún otro', () {
      final ContrasenaDeRecuperacion c = ContrasenaDeRecuperacion.desdeBytes(_bytesConocidos);
      expect(c.esElUltimoGrupo('E209'), isTrue);
      expect(c.esElUltimoGrupo(' e2o9 '), isTrue);
      for (final String otro in <String>['0M30', '', '209', 'E208', _textoConocido]) {
        expect(c.esElUltimoGrupo(otro), isFalse, reason: 'Aceptó «$otro»');
      }
    });

    test('su toString no la muestra, ni entera ni por grupos', () {
      final String texto = ContrasenaDeRecuperacion.desdeBytes(_bytesConocidos).toString();
      for (final String parte in <String>['000G40R40M30E209', ..._textoConocido.split('-')]) {
        expect(texto, isNot(contains(parte)));
      }
    });
  });

  group('cuándo dos nombres son el mismo usuario', () {
    test('sin mirar mayúsculas, tildes ni espacios de los extremos', () {
      for (final String otro in <String>['Rafael', 'rafael', 'RAFAEL', 'Rafaél', '  rafael ']) {
        expect(_llamado('Rafael').seLlama(otro), isTrue, reason: 'No reconoció «$otro»');
      }
      expect(_llamado(' Rafaél').seLlama('rafael'), isTrue);
    });

    test('la eñe y la ene son letras distintas, y otro nombre es otra persona', () {
      expect(_llamado('Toña').seLlama('Tona'), isFalse);
      expect(_llamado('Rafael').seLlama('Rafaela'), isFalse);
      expect(_llamado('Rafael').seLlama(''), isFalse);
    });
  });
}
