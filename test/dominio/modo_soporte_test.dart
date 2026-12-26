import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/seguridad/codigo_de_soporte.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/modo_soporte.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';

final DateTime _activado = DateTime.utc(2026, 12, 25, 15);

const Credencial _credencial =
    Credencial(parametros: PoliticaContrasena.vigentes, sal: <int>[1], hash: <int>[2]);

ModoSoporte _modo({DateTime? visto}) => ModoSoporte(
      credencial: _credencial,
      activadoEn: _activado,
      venceEn: DateTime.utc(2026, 12, 28, 15),
      vistoEn: visto ?? _activado,
    );

void main() {
  group('la vigencia', () {
    test('activarlo lo abre por 72 horas justas, desde ese momento', () {
      final ModoSoporte modo = ModoSoporte.desde(_credencial, ahora: _activado);

      expect(modo.activadoEn, _activado);
      expect(modo.venceEn, DateTime.utc(2026, 12, 28, 15));
      expect(modo.vistoEn, _activado);
      expect(modo.intentosFallidos, 0);
      expect(modo.bloqueadoHasta, isNull);
    });

    test('el último instante antes de las 72 horas sí, y las 72 exactas no', () {
      final DateTime fin = _activado.add(const Duration(hours: 72));

      expect(_modo().vigenteEn(_activado), isTrue);
      expect(_modo().vigenteEn(fin.subtract(const Duration(milliseconds: 1))), isTrue);
      expect(_modo().vigenteEn(fin), isFalse);
      expect(_modo().vigenteEn(fin.add(const Duration(days: 300))), isFalse);
    });

    test('atrasar el reloj lo apaga, aunque no llegue a la hora en que se activó', () {
      final DateTime visto = _activado.add(const Duration(hours: 50));
      final ModoSoporte modo = _modo(visto: visto);

      expect(modo.vigenteEn(visto.subtract(const Duration(hours: 1))), isFalse);
      expect(modo.vigenteEn(_activado.subtract(const Duration(days: 1))), isFalse);
      expect(modo.vigenteEn(visto.subtract(const Duration(minutes: 5, milliseconds: 1))), isFalse);
    });

    test('cinco minutos no: es lo que corrige el ajuste automático de la hora', () {
      final DateTime visto = _activado.add(const Duration(hours: 50));

      expect(_modo(visto: visto).vigenteEn(visto.subtract(const Duration(minutes: 5))), isTrue);
      expect(_modo().vigenteEn(_activado.subtract(const Duration(minutes: 5))), isTrue);
    });

    test('la hora local y la UTC del mismo instante dicen lo mismo', () {
      expect(_modo().vigenteEn(_activado.add(const Duration(hours: 1)).toLocal()), isTrue);
      expect(_modo().vigenteEn(_activado.add(const Duration(hours: 72)).toLocal()), isFalse);
    });
  });

  test('un intento fallido cambia el conteo y la espera, y nada más', () {
    final DateTime hasta = _activado.add(const Duration(seconds: 30));
    final ModoSoporte modo = _modo(visto: _activado.add(const Duration(hours: 1)))
        .conIntentosFallidos(5, bloqueadoHasta: hasta);

    expect(modo.intentosFallidos, 5);
    expect(modo.bloqueadoHasta, hasta);
    expect(modo.credencial, _credencial);
    expect(modo.activadoEn, _activado);
    expect(modo.venceEn, DateTime.utc(2026, 12, 28, 15));
    expect(modo.vistoEn, _activado.add(const Duration(hours: 1)));
    expect(modo.conIntentosFallidos(0).bloqueadoHasta, isNull);
  });

  group('el código (§6)', () {
    test('cinco bytes conocidos dan ocho caracteres conocidos, en dos grupos', () {
      final CodigoDeSoporte codigo = CodigoDeSoporte.desdeBytes(const <int>[0, 1, 2, 3, 4]);

      expect(codigo.paraDerivar, '000G40R4');
      expect(codigo.presentado, '000G-40R4');
    });

    test('se lee con guiones o sin ellos, en minúsculas y con las letras que se confunden', () {
      expect(CodigoDeSoporte.normalizar(' ooog-4or4 '), '000G40R4');
      expect(CodigoDeSoporte.normalizar('000g 40r4'), '000G40R4');
    });

    test('con otra cantidad de azar no se arma, y el error no dice los bytes', () {
      expect(
        () => CodigoDeSoporte.desdeBytes(const <int>[201, 202, 203, 204]),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => '$e', 'texto',
            allOf(contains('5'), isNot(contains('201'))))),
      );
    });

    test('toString no lo dice', () {
      expect('${CodigoDeSoporte.desdeBytes(const <int>[0, 1, 2, 3, 4])}',
          isNot(anyOf(contains('000G'), contains('40R4'))));
    });
  });
}
