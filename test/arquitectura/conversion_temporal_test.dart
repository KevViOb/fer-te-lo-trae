import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

const String _puntoUnico = 'lib/adaptadores/salida/persistencia/marca_de_tiempo.dart';

void main() {
  group('conversión de fechas en la frontera de persistencia', () {
    test('existe un único punto de conversión', () {
      expect(File(_puntoUnico).existsSync(), isTrue);
    });

    test('ningún otro archivo convierte epochs por su cuenta', () {
      final RegExp conversion =
          RegExp(r'fromMillisecondsSinceEpoch|millisecondsSinceEpoch');

      final List<File> archivos = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();

      expect(archivos, isNotEmpty, reason: 'Este inventario vino vacío, así que el recorrido de abajo no miró ni un archivo y '
            'la prueba habría pasado sin comprobar nada. Es la lección: una prueba que no puede '
            'fallar no es evidencia de nada.');

      final List<String> infractores = archivos
          .where((File f) => !f.path.replaceAll(r'\', '/').endsWith(_puntoUnico))
          .where((File f) => conversion.hasMatch(sinComentarios(f.readAsStringSync())))
          .map((File f) => f.path.replaceAll(r'\', '/'))
          .toList();

      expect(
        infractores,
        isEmpty,
        reason: 'Cada conversión suelta es una oportunidad de repetir el defecto de la '
            'fecha en hora local. Lo que se guarda es un instante absoluto y lo que se lee '
            'vuelve en UTC; eso se decide en un solo archivo.\n\n'
            '${infractores.join('\n')}\n',
      );
    });

    test('el punto único devuelve siempre UTC', () {
      final String fuente = sinComentarios(File(_puntoUnico).readAsStringSync());
      expect(fuente, contains('isUtc: true'));
      expect(fuente, contains('toUtc()'));
    });
  });
}
