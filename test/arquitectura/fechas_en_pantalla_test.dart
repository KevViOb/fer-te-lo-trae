import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

final List<RegExp> _alReves = <RegExp>[
  RegExp(r'(?<!\bmotivo|\bthis|\bwidget)\.texto\b'),
  RegExp(r'toIso8601String'),

  RegExp(r'\$\{(?![^}]*bloque\.)[^}]*\b(desde|hasta|diaContable|_elegido)\}'),
  RegExp(r'\$(desde|hasta|diaContable|_elegido)\b'),

  RegExp(r'\b\w*[dD]os\(\w+\.(day|month)\)'),
  RegExp(r'\$\{\w+\.(day|month|year)\}'),
];

bool _escribeAlReves(String fuente) => _alReves.any((RegExp r) => r.hasMatch(fuente));

void main() {
  test('ninguna pantalla escribe un día como se guarda', () {
    final List<File> pantallas = Directory('lib/adaptadores/entrada')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'))
        .toList();
    expect(pantallas, isNotEmpty);

    expect(
      <String>[
        for (final File f in pantallas)
          for (final (int n, String linea)
              in sinComentarios(f.readAsStringSync()).split('\n').indexed)
            if (_escribeAlReves(linea)) '${f.path}:${n + 1}  ${linea.trim()}',
      ],
      isEmpty,
      reason: 'Use diaEnPantalla, fechaEnLocal o emisionEnLocal de control_de_periodo.dart.',
    );
  });

  test('la red ve cada forma de escribirlo al revés', () {
    for (final String mala in <String>[
      r"Text(elegido.texto)",
      r"'el ${periodo.desde.texto}'",
      r"'el ${periodo.desde}'",
      r"'día $diaContable'",
      r"momento.toIso8601String()",
      r"'${t.year}-${t.month}'",
      r"'${dos(t.day)}'",
    ]) {
      expect(_escribeAlReves(mala), isTrue, reason: mala);
    }
    for (final String buena in <String>[
      r"'Motivo: ${anulacion.motivo.texto}'",
      r"'del ${equipo.bloque.desde} al ${equipo.bloque.hasta}'",
      r"diaEnPantalla(periodo.desde)",
    ]) {
      expect(_escribeAlReves(buena), isFalse, reason: buena);
    }
  });
}
