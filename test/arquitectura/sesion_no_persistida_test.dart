import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

const String _rutaEsquema = 'lib/adaptadores/salida/persistencia/esquema.dart';
const String _carpetaPersistencia = 'lib/adaptadores/salida/persistencia';
const String _rutaPubspec = 'pubspec.yaml';

/// Las tablas que el esquema tiene hoy.
const Set<String> _tablasDeclaradas = <String>{
  'usuarios',
  'bitacora',
  'dispositivo',
  'secuencias',
  'clientes',
  'documentos',
  'lineas_documento',

  'pagos',

  'documentos_nuevo',

  'cuentas_por_cobrar',

  'abonos',

  'anulaciones',

  'recuperacion',

  'modo_soporte',

  'ingreso',

  'equipos_conocidos',
};

/// Librerías de almacenamiento clave-valor, que son el camino corto para guardar un identificador
/// de sesión sin tocar el esquema.
const List<String> _libreriasDeAlmacenamiento = <String>[
  'shared_preferences',
  'flutter_secure_storage',
  'hive',
  'get_storage',
];

String _leer(String ruta) {
  final File archivo = File(ruta);
  expect(archivo.existsSync(), isTrue, reason: 'No existe $ruta');
  return archivo.readAsStringSync();
}

void main() {
  group('ninguna sesión sobrevive al cierre', () {
    test('el esquema declara exactamente las tablas de esta historia', () {
      final String esquema = sinComentarios(_leer(_rutaEsquema));

      final Set<String> tablas = RegExp(r'CREATE TABLE\s+(\w+)')
          .allMatches(esquema)
          .map((RegExpMatch m) => m.group(1)!)
          .toSet();

      expect(
        tablas,
        _tablasDeclaradas,
        reason: 'El esquema cambió de tablas. Si la nueva guarda sesiones, el criterio de aceptación dejó de '
            'cumplirse; si no, actualizá el inventario de esta prueba a propósito.',
      );
    });

    test('ningún adaptador de persistencia conoce el tipo Sesion', () {
      final List<File> archivos = Directory(_carpetaPersistencia)
          .listSync()
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();

      expect(archivos, isNotEmpty, reason: 'No se encontró la carpeta de persistencia');

      for (final File archivo in archivos) {
        expect(
          sinComentarios(archivo.readAsStringSync()),
          isNot(contains('Sesion')),
          reason: '${archivo.path} menciona Sesion. La sesión no se guarda: vive mientras la '
              'aplicación está abierta y muere con ella.',
        );
      }
    });

    test('el proyecto no declara librerías de almacenamiento clave-valor', () {
      final Set<String> declaradas = _leer(_rutaPubspec)
          .split(String.fromCharCode(10))
          .map((String l) => RegExp(r'^  (\w[\w_]*):').firstMatch(l)?.group(1))
          .whereType<String>()
          .toSet();

      final Set<String> intrusas =
          declaradas.intersection(_libreriasDeAlmacenamiento.toSet());

      expect(
        intrusas,
        isEmpty,
        reason: 'Aparecieron: ${intrusas.join(", ")}. Es el camino corto para guardar un '
            'identificador de sesión sin tocar el esquema. Si entró por otro motivo, revisá '
            'que nadie la use para eso y actualizá esta prueba a propósito.',
      );
    });
  });
}
