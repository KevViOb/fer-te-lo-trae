import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

void main() {
  test('ningún campo oculto fuera de CampoSecreto', () {
    final List<String> fuera = <String>[
      for (final File f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            !f.path.endsWith('campo_secreto.dart') &&
            sinComentarios(f.readAsStringSync()).contains('obscureText'))
          f.path,
    ];

    expect(fuera, isEmpty);
  });
}
