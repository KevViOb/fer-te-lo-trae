/// Leer lo que un PDF dice.
library;

import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:typed_data';

/// Si el papel dice [texto].
bool dice(Uint8List pdf, String texto) {
  final List<String> flujos = flujosDe(pdf);
  return _dicen(flujos, _tablas(flujos), texto);
}

/// En cuántas hojas están juntos todos los [textos].
int hojasQueDicen(Uint8List pdf, List<String> textos) {
  final List<String> flujos = flujosDe(pdf);
  final List<Map<String, int>> tablas = _tablas(flujos);
  return flujos
      .where((String hoja) => textos.every((String t) => _dicen(<String>[hoja], tablas, t)))
      .length;
}

/// Lo que el PDF lleva adentro, descomprimido.
List<String> flujosDe(Uint8List pdf) {
  final String crudo = latin1.decode(pdf);
  final List<String> flujos = <String>[];
  for (final RegExpMatch flujo
      in RegExp(r'stream\r?\n([\s\S]*?)\r?\n?endstream').allMatches(crudo)) {
    final List<int> bytes = latin1.encode(flujo.group(1)!);
    try {
      flujos.add(latin1.decode(zlib.decode(bytes)));
    } on FormatException {
      flujos.add(flujo.group(1)!);
    }
  }
  return flujos;
}

/// De glifo a letra, una por fuente.
List<Map<String, int>> _tablas(List<String> flujos) {
  final RegExp par = RegExp(r'<([0-9a-fA-F]{4})>\s*<([0-9a-fA-F]{4})>');
  return <Map<String, int>>[
    for (final String f in flujos)
      if (f.contains('beginbfchar'))
        <String, int>{
          for (final RegExpMatch m in par.allMatches(f.substring(f.indexOf('beginbfchar'))))
            m.group(1)!.toLowerCase(): int.parse(m.group(2)!, radix: 16),
        },
  ];
}

bool _dicen(List<String> flujos, List<Map<String, int>> tablas, String texto) {
  final String buscado = texto.replaceAll(' ', '');

  return tablas.any((Map<String, int> tabla) {
    final StringBuffer leido = StringBuffer();
    for (final String flujo in flujos) {
      for (final RegExpMatch cadena in RegExp(r'<((?:[0-9a-fA-F]{4})+)>').allMatches(flujo)) {
        final String glifos = cadena.group(1)!.toLowerCase();
        for (int i = 0; i < glifos.length; i += 4) {
          final int? letra = tabla[glifos.substring(i, i + 4)];
          if (letra != null && letra != 32) {
            leido.writeCharCode(letra);
          }
        }
      }
    }
    return leido.toString().contains(buscado);
  });
}
