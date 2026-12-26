import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/comprobar_pareja.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/direccion_de_equipo.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/equipo_presentado.dart';

EquipoPresentado _equipo(String id, BloqueDeNumeracion bloque, {int version = 15}) =>
    EquipoPresentado(
      id: id,
      equipo: 'Equipo $id',
      bloque: bloque,
      versionDeLaBase: version,
      persona: 'Persona',
    );

final BloqueDeNumeracion _deRafael = EquipoDelNegocio.celularRafael.bloque;
final BloqueDeNumeracion _deGabriela = EquipoDelNegocio.celularGabriela.bloque;

EquipoPresentado _recibir({
  String id = 'id-1',
  String equipo = 'Celular de Rafael',
  int desde = 1,
  int hasta = 4999,
  int version = 15,
  String persona = 'Rafael',
}) =>
    EquipoPresentado.recibido(
      id: id,
      equipo: equipo,
      desde: desde,
      hasta: hasta,
      versionDeLaBase: version,
      persona: persona,
    );

void main() {
  group('comprobarPareja', () {
    test('los tres equipos del negocio son compatibles entre sí', () {
      for (final EquipoDelNegocio uno in EquipoDelNegocio.values) {
        for (final EquipoDelNegocio otro in EquipoDelNegocio.values) {
          if (uno != otro) {
            expect(comprobarPareja(_equipo(uno.clave, uno.bloque), _equipo(otro.clave, otro.bloque)),
                isA<ParejaCompatible>());
          }
        }
      }
    });

    test('con el mismo bloque no, y lo dicen los dos lados', () {
      final EquipoPresentado uno = _equipo('a', _deRafael);
      final EquipoPresentado otro = _equipo('b', _deRafael);
      expect(comprobarPareja(uno, otro), isA<MismoBloque>());
      expect(comprobarPareja(otro, uno), isA<MismoBloque>());
    });

    test('con un solo número en común ya se repetirían, así que tampoco', () {
      final EquipoPresentado uno = _equipo('a', const BloqueDeNumeracion(desde: 1, hasta: 5000));
      final EquipoPresentado otro = _equipo('b', _deGabriela);
      expect(comprobarPareja(uno, otro), isA<MismoBloque>());
      expect(comprobarPareja(otro, uno), isA<MismoBloque>());
    });

    test('dice cuál actualizar, visto desde los dos', () {
      final EquipoPresentado viejo = _equipo('a', _deRafael, version: 14);
      final EquipoPresentado nuevo = _equipo('b', _deGabriela);
      expect(comprobarPareja(viejo, nuevo), isA<HayQueActualizarEste>());
      expect(comprobarPareja(nuevo, viejo), isA<HayQueActualizarElOtro>());
    });

    test('con el mismo bloque y versiones distintas manda el bloque', () {
      final EquipoPresentado viejo = _equipo('a', _deRafael, version: 14);
      final EquipoPresentado nuevo = _equipo('b', _deRafael);
      expect(comprobarPareja(viejo, nuevo), isA<MismoBloque>());
      expect(comprobarPareja(nuevo, viejo), isA<MismoBloque>());
    });

    test('consigo mismo no se conecta, y lo dice así y no como bloque repetido', () {
      final EquipoPresentado uno = _equipo('a', _deRafael);
      expect(comprobarPareja(uno, uno), isA<EsEsteMismoEquipo>());
    });
  });

  group('lo que manda el otro equipo es texto ajeno', () {
    test('un nombre normal queda igual, con sus tildes', () {
      final EquipoPresentado otro = _recibir(equipo: 'Celular de Gabriela', persona: 'José Ñandú');
      expect(otro.equipo, 'Celular de Gabriela');
      expect(otro.persona, 'José Ñandú');
      expect(otro.bloque, _deRafael);
      expect(otro.versionDeLaBase, 15);
    });

    test('se le sacan los renglones y los caracteres que no se ven o dan vuelta el texto', () {
      final EquipoPresentado otro = _recibir(
        equipo: '  Celular\r\nde\tRafael\u0000 ',
        persona: 'Ra\u202Efael\u200B\u2066\uFEFF',
      );
      expect(otro.equipo, 'Celular de Rafael');
      expect(otro.persona, 'Rafael');
    });

    test('se recorta a cuarenta caracteres, sin partir ninguno', () {
      final EquipoPresentado otro = _recibir(equipo: 'a' * 500, persona: 'A${'😀' * 60}');
      expect(otro.equipo, 'a' * 40);
      expect(otro.persona, 'A${'😀' * 39}');
    });

    test('tiene que tener una letra o un número que se vea', () {
      for (final String nada in <String>[
        '...',
        '-',
        '😀',
        '\u2800\u2800',
        '\u3164\u3164',
        '\u115F\u1160\uFFA0',
        '\u0301\u0301',
        '${'.' * 40}Rafael',
      ]) {
        expect(() => _recibir(equipo: nada), throwsA(isA<PresentacionIlegible>()),
            reason: nada.runes.map((int r) => r.toRadixString(16)).join(' '));
        expect(() => _recibir(persona: nada), throwsA(isA<PresentacionIlegible>()));
      }
      expect(_recibir(equipo: '2').equipo, '2');
      expect(_recibir(persona: 'Ñ').persona, 'Ñ');
      expect(_recibir(persona: 'Ra\u3164fael').persona, 'Rafael');
    });

    test('las tildes apiladas se cortan en dos: más tapan los renglones de al lado', () {
      expect(_recibir(persona: 'Jose\u0301').persona, 'Jose\u0301');
      expect(_recibir(persona: 'e\u0302\u0301').persona, 'e\u0302\u0301');
      expect(_recibir(persona: 'Ra${'\u0301' * 30}fael').persona, 'Ra\u0301\u0301fael');
      expect(_recibir(persona: 'Ra${'\u0301\u200B' * 30}fael').persona, 'Ra\u0301\u0301fael',
          reason: 'Ni poniendo entre una y otra algo que no se ve.');
    });

    test('lo que no tiene sentido se rechaza entero', () {
      for (final EquipoPresentado Function() mala in <EquipoPresentado Function()>[
        () => _recibir(equipo: ' \n '),
        () => _recibir(persona: '\u200B'),
        () => _recibir(id: ''),
        () => _recibir(id: 'x' * 65),
        () => _recibir(id: 'a\nb'),
        () => _recibir(desde: 0),
        () => _recibir(desde: 500, hasta: 10),
        () => _recibir(version: 0),
      ]) {
        expect(mala, throwsA(isA<PresentacionIlegible>()));
      }
    });
  });

  group('la dirección escrita a mano', () {
    test('se lee con y sin puerto, y con espacios alrededor', () {
      final DireccionDeEquipo? sin = DireccionDeEquipo.deTexto(' 192.168.1.20 ');
      expect(sin?.anfitrion, '192.168.1.20');
      expect(sin?.puerto, isNull);
      expect('$sin', '192.168.1.20');
      final DireccionDeEquipo? con = DireccionDeEquipo.deTexto('10.0.2.2:50123');
      expect(con?.anfitrion, '10.0.2.2');
      expect(con?.puerto, 50123);
      expect('$con', '10.0.2.2:50123');
    });

    test('lo que no es una dirección con números no se acepta', () {
      for (final String escrita in <String>[
        '',
        'computadora',
        'ejemplo.com',
        '192.168.1',
        '192.168.1.1.1',
        '192.168.1.256',
        '192.168.01.1',
        '192.168.1.-1',
        '192.168.1.1:',
        '192.168.1.1:0',
        '192.168.1.1:65536',
        '192.168.1.1:80:80',
        '192.168.1.1/24',
        '3232235777',
        '0x0a.0.0.1',
        '::1',
      ]) {
        expect(DireccionDeEquipo.deTexto(escrita), isNull, reason: 'Se leyó «$escrita»');
      }
    });

    test('sabe cuáles son de red privada, en los dos bordes de cada tramo', () {
      const Map<String, bool> casos = <String, bool>{
        '9.255.255.255': false,
        '10.0.0.0': true,
        '10.255.255.255': true,
        '11.0.0.0': false,
        '172.15.255.255': false,
        '172.16.0.0': true,
        '172.31.255.255': true,
        '172.32.0.0': false,
        '192.167.255.255': false,
        '192.168.0.0': true,
        '192.168.255.255': true,
        '192.169.0.0': false,
        '169.254.10.20': false,
        '8.8.8.8': false,
        '127.0.0.1': false,
        '0.0.0.0': false,
        '255.255.255.255': false,
        '224.0.0.1': false,
      };
      casos.forEach((String texto, bool privada) {
        final DireccionDeEquipo? direccion = DireccionDeEquipo.deTexto(texto);
        expect(direccion, isNotNull, reason: texto);
        expect(direccion!.esDeRedPrivada, privada, reason: texto);
      });
    });
  });
}
