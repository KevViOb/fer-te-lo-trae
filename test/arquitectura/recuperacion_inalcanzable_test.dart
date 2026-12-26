import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

const String _casos = 'lib/nucleo/aplicacion/casos';

const List<String> _deLaHistoria = <String>[
  '$_casos/preparar_recuperacion.dart',
  '$_casos/crear_propietario.dart',
  '$_casos/crear_colaboradora.dart',
  '$_casos/cambiar_contrasena_de_colaboradora.dart',
  '$_casos/verificar_recuperacion.dart',
  '$_casos/recuperar_acceso.dart',
  '$_casos/renovar_recuperacion.dart',
  '$_casos/revisar_usuario_inicial.dart',
  '$_casos/estrenar_colaboradora.dart',
  '$_casos/cambiar_mi_contrasena.dart',
];

String _leer(String ruta) {
  final File archivo = File(ruta);
  expect(archivo.existsSync(), isTrue, reason: 'No existe $ruta');
  return sinComentarios(archivo.readAsStringSync());
}

/// Los archivos de `lib/` cuyo código cumple [patron].
List<String> _losQueDicen(RegExp patron) => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((File f) => f.path.endsWith('.dart'))
    .where((File f) => patron.hasMatch(sinComentarios(f.readAsStringSync())))
    .map((File f) => f.path.replaceAll(r'\', '/'))
    .toList();

void main() {
  test('lo verificado y lo preparado solo los fabrica el caso de uso que los da', () {
    for (final (String clase, String ruta) in <(String, String)>[
      ('RecuperacionVerificada', '$_casos/verificar_recuperacion.dart'),
      ('RecuperacionPreparada', '$_casos/preparar_recuperacion.dart'),
    ]) {
      expect(RegExp('$clase\\._\\(').allMatches(_leer(ruta)), hasLength(2), reason: clase);

      expect(RegExp("(?<!')$clase(\\.\\w+)?\\(").allMatches(_leer(ruta)).map((Match m) => m[0]).toSet(),
          <String>{'$clase._('},
          reason: 'Un constructor público dejaría que cualquiera fabrique una $clase.');
      expect(_leer(ruta), isNot(contains("part '")));
    }
  });

  test('recuperar exige lo verificado, y lo del propietario exige un permiso sensible', () {
    expect(_leer('$_casos/recuperar_acceso.dart'),
        contains('required RecuperacionVerificada verificada,'));
    for (final String caso in <String>[
      'crear_colaboradora',
      'cambiar_contrasena_de_colaboradora',
      'renovar_recuperacion',
    ]) {
      final String codigo = _leer('$_casos/$caso.dart');
      expect(codigo, contains('required PermisoSensible permiso,'), reason: caso);
      expect(codigo, contains('exigirPara(Accion.administrarUsuarios, idUsuario)'), reason: caso);
    }
  });

  test('ningún caso de uso de la historia conoce una Sesion, y solo abren una las tres formas de entrar', () {
    for (final String ruta in _deLaHistoria) {
      expect(RegExp(r'\bSesion\b').hasMatch(_leer(ruta)), isFalse, reason: ruta);
    }

    expect(
      _losQueDicen(RegExp(r'\bSesion\(')),
      unorderedEquals(<String>[
        '$_casos/iniciar_sesion.dart',
        '$_casos/entrar_como_soporte.dart',
        '$_casos/entrar_con_el_equipo.dart',
        'lib/nucleo/seguridad/sesion.dart',
      ]),
    );
  });

  test('solo EntrarComoSoporte le dice a la guardia con qué código se entró', () {
    expect(_losQueDicen(RegExp(r'_entroCon = ')), <String>['$_casos/entrar_como_soporte.dart']);
    expect(_losQueDicen(RegExp(r'\bEntroSoporte(\._)?\(')), <String>['$_casos/entrar_como_soporte.dart']);
  });
}
