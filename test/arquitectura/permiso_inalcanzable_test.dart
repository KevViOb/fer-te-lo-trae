import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

const String _rutaControl = 'lib/nucleo/seguridad/control_de_acceso.dart';
const String _rutaPermiso = 'lib/nucleo/seguridad/permiso.dart';

String _leer(String ruta) {
  final File archivo = File(ruta);
  expect(archivo.existsSync(), isTrue, reason: 'No existe $ruta');
  return sinComentarios(archivo.readAsStringSync());
}

void main() {
  group('el permiso solo lo puede fabricar el control de acceso', () {
    test('los constructores de los permisos son privados', () {
      final String permiso = _leer(_rutaPermiso);

      expect(permiso, contains('const PermisoSensible._('),
          reason: 'Sin constructor privado, cualquier caso de uso podría fabricarse su '
              'propio permiso y el criterio de aceptación quedaría sostenido solo por disciplina.');
      expect(permiso, contains('const PermisoSimple._('));
    });

    test('el permiso es una part de la biblioteca del control de acceso', () {
      expect(_leer(_rutaPermiso), contains("part of 'control_de_acceso.dart';"));
      expect(_leer(_rutaControl), contains("part 'permiso.dart';"));
    });

    test('esa biblioteca son dos archivos y nada más', () {
      final Iterable<RegExpMatch> partes =
          RegExp(r"^\s*part\s+'", multiLine: true).allMatches(_leer(_rutaControl));
      expect(partes, hasLength(1),
          reason: 'La biblioteca de ControlDeAcceso tiene que seguir siendo mínima: '
              'control_de_acceso.dart y permiso.dart, nada más.');
    });

    test('ningún otro archivo se declara part de esa biblioteca', () {
      final List<String> intrusos = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .where((File f) => !f.path.replaceAll(r'\', '/').endsWith(_rutaPermiso))
          .where((File f) =>
              sinComentarios(f.readAsStringSync())
                  .contains("part of 'control_de_acceso.dart'"))
          .map((File f) => f.path)
          .toList();

      expect(intrusos, isEmpty);
    });

    test('nadie fuera de esa biblioteca invoca el constructor privado', () {
      final List<String> intrusos = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .where((File f) {
            final String ruta = f.path.replaceAll(r'\', '/');
            return !ruta.endsWith(_rutaPermiso) && !ruta.endsWith(_rutaControl);
          })
          .where((File f) =>
              sinComentarios(f.readAsStringSync()).contains('PermisoSensible._('))
          .map((File f) => f.path)
          .toList();

      expect(intrusos, isEmpty,
          reason: 'Si esto falla, alguien encontró la forma de fabricar un permiso fuera '
              'del control de acceso, y el criterio de aceptación dejó de estar garantizado.');
    });

    test('el permiso lleva a quién y para qué, y sabe verificarlo', () {
      final String permiso = _leer(_rutaPermiso);

      expect(permiso, contains('final String idUsuario;'));
      expect(permiso, contains('final Accion accion;'));
      expect(permiso, contains('void exigirPara('),
          reason: 'Un permiso genérico convertiría «probé mi huella para anular una venta» '
              'en «puedo además entrar al cierre de caja».');
    });
  });
}
