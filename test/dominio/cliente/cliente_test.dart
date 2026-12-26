import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';

final DateTime _momento = DateTime.utc(2026, 8, 24, 10, 30);

Cliente _cliente({
  String id = 'id-1',
  int codigo = 1,
  String nombre = 'María Rodríguez',
  String? whatsapp,
  String? correo,
}) =>
    Cliente(
      id: id,
      codigo: CodigoCliente(codigo),
      nombre: nombre,
      whatsapp: whatsapp,
      correo: correo,
      creadoEn: _momento,
    );

void main() {
  group('el nombre es lo único obligatorio', () {
    test('se guarda con nombre y sin WhatsApp ni correo', () {
      final Cliente cliente = _cliente();

      expect(cliente.nombre, 'María Rodríguez');
      expect(cliente.whatsapp, isNull);
      expect(cliente.correo, isNull);
    });

    test('rechaza el nombre vacío', () {
      expect(() => _cliente(nombre: ''), throwsA(isA<NombreDeClienteVacio>()));
    });

    test('rechaza el nombre de solo espacios', () {
      expect(() => _cliente(nombre: '   '), throwsA(isA<NombreDeClienteVacio>()));
      expect(() => _cliente(nombre: '\t\n '), throwsA(isA<NombreDeClienteVacio>()));
    });

    test('recorta los extremos y colapsa los espacios internos', () {
      expect(_cliente(nombre: '  María  Rodríguez  ').nombre, 'María Rodríguez');
    });
  });

  group('caracteres que no se ven', () {
    const String invisibles = '\u0000\u0007\u001F\u007F\u0085\u200B\u200E\u200F'
        '\u202A\u202B\u202C\u202D\u202E\u2066\u2067\u2068\u2069\uFEFF';

    test('se quitan de los tres campos', () {
      final Cliente cliente = _cliente(
        nombre: '${invisibles}Ana$invisibles Mora$invisibles',
        whatsapp: '8888${invisibles}1111',
        correo: 'ana$invisibles@correo.example',
      );

      expect(cliente.nombre, 'Ana Mora');
      expect(cliente.whatsapp, '88881111');
      expect(cliente.correo, 'ana@correo.example');
    });

    test('también la marca árabe y los controles de forma en desuso', () {
      const String otros = '\u061C\u206A\u206B\u206C\u206D\u206E\u206F';

      expect(_cliente(nombre: 'Ana$otros Mora').nombre, 'Ana Mora');
    });

    for (final String invisible in <String>[
      '\u180E',
      '\u034F',
      '\u115F',
      '\u1160',
      '\u3164',
      '\uFFA0',
      '\u2800',
      '\uFFF9\uFFFA\uFFFB',
      '\u{E0000}\u{E0041}\u{E007F}',
    ]) {
      final String codigos =
          invisible.runes.map((int r) => r.toRadixString(16).toUpperCase()).join(' ');
      test('un nombre hecho solo de U+$codigos se rechaza', () {
        expect(() => _cliente(nombre: invisible), throwsA(isA<NombreDeClienteVacio>()));
      });
    }

    test('una bandera hecha con etiquetas se conserva entera', () {
      const String bandera =
          '\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}';

      expect(_cliente(nombre: 'Ana $bandera').nombre, 'Ana $bandera');
      expect(_cliente(nombre: bandera).nombre, bandera);
    });

    test('tabulador y salto de línea siguen contando como espacio', () {
      expect(_cliente(nombre: 'Ana\tMora\r\nRojas').nombre, 'Ana Mora Rojas');
    });

    test('el enlace de ancho cero que arma un emoji se conserva', () {
      expect(_cliente(nombre: 'Ana \u{1F469}\u200D\u{1F373}').nombre,
          'Ana \u{1F469}\u200D\u{1F373}');
    });

    for (final (String caso, String nombre) in <(String, String)>[
      ('solo invisibles', invisibles),
      ('solo enlaces de ancho cero', '\u200D \u200C\u2060'),
      ('solo un selector de variante y un guion opcional', '\uFE0F\u00AD'),
    ]) {
      test('un nombre de $caso se rechaza como vacío', () {
        expect(() => _cliente(nombre: nombre), throwsA(isA<NombreDeClienteVacio>()));
      });
    }

    test('un WhatsApp sin nada visible queda sin dato', () {
      expect(_cliente(whatsapp: '\u200D', correo: '\u200B').whatsapp, isNull);
      expect(_cliente(correo: '\u200B').correo, isNull);
    });
  });

  group('WhatsApp y correo se aceptan como se escriban', () {
    test('acepta un teléfono con signo, espacios o guiones', () {
      expect(_cliente(whatsapp: '+506 8888 8888').whatsapp, '+506 8888 8888');
      expect(_cliente(whatsapp: '8888-8888').whatsapp, '8888-8888');
      expect(_cliente(whatsapp: '88888888').whatsapp, '88888888');
    });

    test('acepta un correo que un patrón estricto rechazaría', () {
      expect(_cliente(correo: 'rafael@casa').correo, 'rafael@casa');
    });

    test('una cadena en blanco vale lo mismo que no haberla escrito', () {
      expect(_cliente(whatsapp: '   ').whatsapp, isNull);
      expect(_cliente(correo: '').correo, isNull);
    });
  });

  group('dos clientes pueden llamarse igual', () {
    test('el nombre no identifica; el código sí', () {
      final Cliente uno = _cliente(id: 'id-1', codigo: 1);
      final Cliente otro = _cliente(id: 'id-2', codigo: 2);

      expect(uno.nombre, otro.nombre);
      expect(uno.codigo, isNot(otro.codigo));
    });
  });

  group('editar conserva el código', () {
    test('cambia los tres campos y el código sigue siendo el mismo', () {
      final Cliente antes = _cliente(codigo: 42, whatsapp: '88888888');
      final Cliente despues = antes.conDatos(
        nombre: 'María R. Solano',
        whatsapp: '77777777',
        correo: 'maria@correo.com',
      );

      expect(despues.nombre, 'María R. Solano');
      expect(despues.whatsapp, '77777777');
      expect(despues.correo, 'maria@correo.com');
      expect(despues.codigo, const CodigoCliente(42));
    });

    test('lo que no se pasa no se pierde', () {
      final Cliente antes = _cliente(whatsapp: '88888888', correo: 'a@b.com');
      final Cliente despues = antes.conDatos(nombre: 'Otro nombre');

      expect(despues.whatsapp, '88888888');
      expect(despues.correo, 'a@b.com');
    });

    test('conserva el identificador y el instante de alta', () {
      final Cliente despues = _cliente(id: 'id-9').conDatos(nombre: 'Otro');

      expect(despues.id, 'id-9');
      expect(despues.creadoEn, _momento);
    });

    test('la validación del nombre también rige al editar', () {
      expect(() => _cliente().conDatos(nombre: '  '), throwsA(isA<NombreDeClienteVacio>()));
    });
  });
}
