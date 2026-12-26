import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

const String _persistencia = 'lib/adaptadores/salida/persistencia/';

void main() {
  test('solo la persistencia rehidrata un motivo de anulación', () {
    final List<String> usos = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'))
        .where((File f) =>
            sinComentarios(f.readAsStringSync()).contains('MotivoDeAnulacion.rehidratado('))
        .map((File f) => f.path.replaceAll(r'\', '/'))

        .where((String ruta) => ruta != 'lib/nucleo/dominio/auditoria/anulacion.dart')
        .toList();

    expect(usos, isNotEmpty);
    expect(
      usos.where((String ruta) => !ruta.startsWith(_persistencia)),
      isEmpty,
      reason: 'Fuera de la persistencia, el motivo se construye con MotivoDeAnulacion(texto), que '
          'es el que exige que diga algo.',
    );
  });
}
