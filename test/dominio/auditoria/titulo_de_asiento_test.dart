import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/titulo_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/valor/texto_plegado.dart';

/// Los tipos se leen del archivo fuente.
List<String> _tipos() => RegExp(r"static const String \w+\s*=\s*'([^']+)';")
    .allMatches(File('lib/nucleo/dominio/auditoria/asiento_bitacora.dart').readAsStringSync())
    .map((RegExpMatch m) => m.group(1)!)
    .toList();

void main() {
  test('cada tipo de asiento tiene su título, y ninguno repite otro', () {
    final List<String> tipos = _tipos();

    expect(tipos.length, greaterThanOrEqualTo(27), reason: 'la lectura no encontró los tipos');
    for (final String tipo in tipos) {
      expect(tituloDeAsiento(tipo), isNot(anyOf('', 'Otro hecho')), reason: tipo);
      expect(tituloDeAsiento(tipo), isNot(contains('_')), reason: tipo);
    }
    expect(tipos.map(tituloDeAsiento).toSet(), hasLength(tipos.length));
  });

  test('el intento fallido no afirma que fue la contraseña: el usuario puede no existir', () {
    expect(tituloDeAsiento(AsientoDeSeguridad.intentoFallido), 'Intento de ingreso fallido');
  });

  test('cada título habla de lo que dice su tipo', () {
    const Map<String, String> dicho = <String, String>{
      'camino': 'en lugar', 'alternativo': 'contraseña', 'usada': 'acceso', 'dispositivo': 'equipo',
      'registrado': 'configurad', 'exportacion': 'exporta', 'guardar': 'no se termin',
      'pareja': 'equipo', 'rechazada': 'no pudieron', 'quemado': 'agotado',
      'pasados': 'sincroniz', 'conflicto': 'dos equipos', 'repetida': 'más de una',
      'base': 'información', 'fallida': 'no se pudo', 'sacado': 'preparado',
    };
    for (final String tipo in _tipos()) {
      final List<String> partes = tipo.split('.');
      final List<String> palabras = <String>[
        ...partes.last.split('_'),

        if (!partes.last.contains('_') || partes.first == 'recuperacion') partes.first,
      ];
      for (final String palabra in palabras) {
        if (<String>{'sin', 'por', 'de', 'del'}.contains(palabra)) {
          continue;
        }
        final String raiz =
            dicho[palabra] ?? palabra.substring(0, palabra.length < 5 ? palabra.length : 5);
        expect(plegado(tituloDeAsiento(tipo)), contains(plegado(raiz)), reason: '$tipo: $palabra');
      }
    }
  });

  test('los ocho asientos nuevos, con su título', () {
    expect(tituloDeAsiento('respaldo.sacado'), 'Respaldo preparado');
    expect(tituloDeAsiento('respaldo.guardado'), 'Respaldo guardado');
    expect(tituloDeAsiento('respaldo.sin_guardar'), 'Respaldo que no se terminó de guardar');
    expect(tituloDeAsiento('respaldo.restaurado'), 'Respaldo restaurado');
    expect(tituloDeAsiento('respaldo.base_recuperada'), 'Información recuperada de una copia');
    expect(tituloDeAsiento('respaldo.copia_fallida'), 'No se pudo guardar la copia automática');
    expect(tituloDeAsiento('respaldo.numeracion_ajustada'), 'Numeración ajustada');
    expect(tituloDeAsiento('instalacion.equipo_nuevo'), 'Equipo marcado como nuevo');
  });

  test('los del modo soporte, con su título', () {
    expect(tituloDeAsiento('soporte.activado'), 'Modo soporte activado');
    expect(tituloDeAsiento('soporte.apagado'), 'Modo soporte apagado');
    expect(tituloDeAsiento('soporte.caducado'), 'Modo soporte caducado');
    expect(tituloDeAsiento('soporte.entrada'), 'Entrada de soporte');
    expect(tituloDeAsiento('soporte.codigo_fallido'), 'Código de soporte fallido');
    expect(tituloDeAsiento('soporte.diagnostico_visto'), 'Diagnóstico visto por soporte');
    expect(tituloDeAsiento('soporte.diagnostico_copiado'), 'Diagnóstico copiado por soporte');
    expect(tituloDeAsiento('soporte.registro_visto'), 'Registro visto por soporte');
  });

  test('uno que esta versión no conoce', () {
    expect(tituloDeAsiento('algo.de_manana'), 'Otro hecho');
  });
}
