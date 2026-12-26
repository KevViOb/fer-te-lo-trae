import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Las barras que no llevan el botón, con su motivo.
const Map<String, String> _sinBoton = <String, String>{
  'pantalla_de_ingreso_de_soporte.dart': 'todavía no hay sesión ni inicio al que volver',
  'pantalla_del_codigo_de_soporte.dart': 'el código se ve una sola vez: se sale confirmándolo',
  'pantalla_de_recuperacion.dart': 'todavía no hay sesión ni inicio al que volver',
};

void main() {
  test('toda barra lleva el botón de inicio', () {
    final Map<String, (int, int)> faltan = <String, (int, int)>{};
    for (final File archivo
        in Directory('lib/adaptadores/entrada').listSync().whereType<File>()) {
      final String nombre = archivo.uri.pathSegments.last;
      final String codigo = archivo.readAsStringSync();
      final int barras = RegExp(r'\bAppBar\(').allMatches(codigo).length;
      final int botones = RegExp(r'\bBotonDeInicio\((?!\{)').allMatches(codigo).length;
      if (!_sinBoton.containsKey(nombre) && botones < barras) {
        faltan[nombre] = (barras, botones);
      }
    }

    expect(faltan, isEmpty);
  });

  test('todo título de barra es el común', () {
    final List<String> faltan = <String>[
      for (final File archivo
          in Directory('lib/adaptadores/entrada').listSync().whereType<File>())
        if (RegExp(r'\bAppBar\(').allMatches(archivo.readAsStringSync()).length >
                RegExp(r'title: (const )?TituloDeBarra\(')
                    .allMatches(archivo.readAsStringSync())
                    .length)
          archivo.uri.pathSegments.last,
    ];

    expect(faltan, isEmpty);
  });

  test('la lista de las que no lo llevan no tiene renglones de más', () {
    for (final String nombre in _sinBoton.keys) {
      final File archivo = File('lib/adaptadores/entrada/$nombre');
      expect(archivo.readAsStringSync(), contains('AppBar('), reason: nombre);
    }
  });
}
