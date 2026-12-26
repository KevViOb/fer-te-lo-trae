import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

/// El único archivo autorizado a leer el reloj del sistema.
const String _adaptadorDelReloj = 'lib/adaptadores/salida/sistema/reloj_del_sistema.dart';

/// Las formas de preguntarle la hora a la máquina.
const List<String> _lecturasDelReloj = <String>[
  'DateTime.now(',
  'DateTime.timestamp(',
  'Stopwatch(',
];

void main() {
  group('el tiempo se inyecta, no se lee', () {
    test('solo el adaptador del reloj le pregunta la hora a la máquina', () {
      final List<String> infractores = <String>[];
      int mirados = 0;

      for (final FileSystemEntity entrada
          in Directory('lib').listSync(recursive: true)) {
        if (entrada is! File || !entrada.path.endsWith('.dart')) {
          continue;
        }
        mirados++;
        final String ruta = entrada.path.replaceAll(r'\', '/');
        if (ruta.endsWith(_adaptadorDelReloj.split('/').last)) {
          continue;
        }

        final String fuente = sinComentarios(entrada.readAsStringSync());
        for (final String lectura in _lecturasDelReloj) {
          if (fuente.contains(lectura)) {
            infractores.add('$ruta → $lectura');
          }
        }
      }

      expect(mirados, greaterThan(0), reason: 'Este inventario vino vacío, así que el recorrido de abajo no miró ni un archivo y '
            'la prueba habría pasado sin comprobar nada. Es la lección: una prueba que no puede '
            'fallar no es evidencia de nada.');

      expect(
        infractores,
        isEmpty,
        reason: 'Estos archivos le preguntan la hora a la máquina en vez de recibir un `Reloj`, '
            'y la decisión existe para que eso no pase: el tiempo se inyecta para poder probar el '
            'corte de las 22:00 y el vencimiento de cotizaciones sin cambiar la hora del equipo. '
            'Si el archivo necesita la hora, que reciba el puerto. Si de verdad corresponde una '
            'excepción, se agrega a este inventario a propósito.\\n\\n${infractores.join('\\n')}',
      );
    });

    test('el adaptador autorizado existe donde este inventario dice', () {
      expect(
        File(_adaptadorDelReloj).existsSync(),
        isTrue,
        reason: 'Si el adaptador del reloj se movió, este inventario apunta a un archivo que ya '
            'no está — y entonces la prueba de arriba deja de excluir al único autorizado.',
      );
    });
  });
}
