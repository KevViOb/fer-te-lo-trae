import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_dispositivo.dart';

/// Los únicos archivos autorizados a nombrar la tabla `dispositivo`.
const Set<String> _autorizadosANombrarla = <String>{
  'lib/adaptadores/salida/persistencia/esquema.dart',
  'lib/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart',
  'lib/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart',
  'lib/adaptadores/salida/persistencia/secuencia_de_clientes_sqlite.dart',
  'lib/adaptadores/salida/persistencia/lector_de_la_base_sqlite.dart',
  'lib/adaptadores/salida/persistencia/restaurador_de_la_base_sqlite.dart',
  'lib/adaptadores/salida/persistencia/estado_de_la_base_sqlite.dart',
};

/// Escrituras que cambiarían un equipo ya registrado.
final List<RegExp> _escriturasProhibidas = <RegExp>[
  RegExp(r'''update\s*\(\s*['"]dispositivo['"]'''),
  RegExp(r'''delete\s*\(\s*['"]dispositivo['"]'''),
  RegExp(r'rawUpdate[^;]*dispositivo', dotAll: true),
  RegExp(r'rawDelete[^;]*dispositivo', dotAll: true),
  RegExp(r'UPDATE\s+dispositivo', caseSensitive: false),
  RegExp(r'DELETE\s+FROM\s+dispositivo', caseSensitive: false),
  RegExp(r'DROP\s+TABLE\s+dispositivo', caseSensitive: false),
];

List<File> _dartsDeLib() {
  final List<File> archivos = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .toList();

  expect(archivos, isNotEmpty, reason: 'Este inventario vino vacío, así que el recorrido de abajo no miró ni un archivo y '
            'la prueba habría pasado sin comprobar nada. Es la lección: una prueba que no puede '
            'fallar no es evidencia de nada.');
  return archivos;
}

String _relativa(File archivo) => archivo.path.replaceAll(r'\', '/');

void main() {
  group('el bloque de numeración es inmutable', () {
    test('ningún archivo de lib actualiza ni borra sobre la tabla dispositivo', () {
      final List<String> infractores = <String>[];

      for (final File archivo in _dartsDeLib()) {
        final String codigo = sinComentarios(archivo.readAsStringSync());
        for (final RegExp prohibida in _escriturasProhibidas) {
          if (prohibida.hasMatch(codigo)) {
            infractores.add('${_relativa(archivo)} coincide con «${prohibida.pattern}»');
          }
        }
      }

      expect(
        infractores,
        isEmpty,
        reason: 'Alguien puede cambiar el bloque de numeración de este equipo, y con eso la '
            'disjunción de los tres tramos deja de estar garantizada.\n'
            '${infractores.join('\n')}\n\n'
            'Si el cambio es deliberado, esta prueba no se afloja en silencio: se registra '
            'como decisión, porque es lo que cierra por construcción el riesgo principal.',
      );
    });

    test('solo los archivos declarados nombran la tabla', () {
      final List<String> inesperados = <String>[];

      for (final File archivo in _dartsDeLib()) {
        final String codigo = sinComentarios(archivo.readAsStringSync());
        if (!codigo.contains("'dispositivo'") && !codigo.contains('"dispositivo"')) {
          continue;
        }
        final String ruta = _relativa(archivo);
        if (!_autorizadosANombrarla.contains(ruta)) {
          inesperados.add(ruta);
        }
      }

      expect(
        inesperados,
        isEmpty,
        reason: 'Hay archivos que tocan la tabla dispositivo sin estar declarados. Cada lugar '
            'que la toca es un lugar donde el bloque podría dejar de ser inmutable, así que '
            'sumarlos al inventario tiene que ser una decisión.\n${inesperados.join('\n')}',
      );
    });

    test('el puerto RepositorioDispositivo no ofrece con qué cambiarlo', () {
      final String fuente = sinComentarios(
          File('lib/nucleo/aplicacion/puertos/salida/repositorio_dispositivo.dart')
              .readAsStringSync());

      final Iterable<String> metodos = RegExp(r'Future<[^>]*>\s+(\w+)\(')
          .allMatches(fuente)
          .map((RegExpMatch m) => m.group(1)!);

      expect(
        metodos.toSet(),
        <String>{'registrado', 'registrar'},
        reason: 'El puerto RepositorioDispositivo ganó o perdió un método. Si permite '
            'modificar el equipo ya registrado, el criterio de aceptación dejó de cumplirse.',
      );
    });

    test('la entidad Dispositivo no expone forma de reemplazar su bloque', () {
      final String fuente = sinComentarios(
          File('lib/nucleo/dominio/numeracion/dispositivo.dart').readAsStringSync());

      for (final String sospechoso in <String>['set bloque', 'copyWith', 'conBloque']) {
        expect(
          fuente.contains(sospechoso),
          isFalse,
          reason: 'Dispositivo expone «$sospechoso». Un objeto que sabe fabricarse con otro '
              'bloque es la mitad del camino para que alguien lo persista.',
        );
      }
    });

    test('el tipo del puerto sigue siendo el que esta prueba cree custodiar', () {
      expect(RepositorioDispositivo, isNotNull);
    });
  });
}
