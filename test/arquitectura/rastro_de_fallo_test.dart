import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

void main() {
  test('solo `dejarRastro` escribe en el registro del sistema', () {
    final RegExp escribe = RegExp(r'\b(debugPrint|print|log|debugPrintStack)\(');
    final List<String> quienes = <String>[
      for (final FileSystemEntity uno in Directory('lib').listSync(recursive: true))
        if (uno is File &&
            uno.path.endsWith('.dart') &&
            escribe.hasMatch(sinComentarios(uno.readAsStringSync())))
          uno.path.replaceAll(r'\', '/'),
    ];

    expect(quienes, <String>['lib/adaptadores/entrada/rastro_de_fallo.dart']);
  });
}
