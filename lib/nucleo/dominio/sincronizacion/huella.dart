/// Cómo saben dos equipos si tienen lo mismo sin mandarse todo.
library;

import 'dart:convert';

import 'registro.dart';

typedef ResumenDeBytes = List<int> Function(List<int> bytes);

/// Qué tiene un equipo.
typedef Indice = Map<ClaveDeRegistro, String>;

String huellaDe(Registro registro, ResumenDeBytes resumen) =>
    _enHexadecimal(resumen(utf8.encode(registro.escritura)));

/// La de todo lo que tiene un equipo, sin que importe en qué orden lo leyó.
String huellaDelConjunto(Indice indice, ResumenDeBytes resumen) {
  final List<String> renglones = <String>[
    for (final MapEntry<ClaveDeRegistro, String> uno in indice.entries)
      '${uno.key.tipo.clave} ${uno.key.id} ${uno.value}',
  ]..sort();
  return _enHexadecimal(resumen(utf8.encode(renglones.join('\n'))));
}

String _enHexadecimal(List<int> bytes) =>
    bytes.map((int byte) => byte.toRadixString(16).padLeft(2, '0')).join();
