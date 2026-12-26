import 'package:sqflite_common/sqlite_api.dart';

/// Lo que hay que saber de las tablas para respaldarlas y volver a ponerlas.
class TablasDelEsquema {
  const TablasDelEsquema._();

  /// Quién entra.
  static const Set<String> deAcceso = <String>{'usuarios', 'recuperacion'};

  /// Lo que nunca sale de este equipo ni entra a él.
  static const Set<String> soloDeEsteEquipo = <String>{
    'modo_soporte',
    'ingreso',
    'equipos_conocidos',
  };

  static const int porTanda = 500;

  /// Cada tabla de la aplicación con sus columnas.
  static Future<Map<String, List<String>>> de(DatabaseExecutor donde) async {
    final Map<String, List<String>> tablas = <String, List<String>>{};
    for (final Map<String, Object?> fila
        in await donde.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'")) {
      final String tabla = fila['name']! as String;

      if (tabla.startsWith('sqlite_') || tabla == 'android_metadata') {
        continue;
      }
      tablas[tabla] = <String>[
        for (final Map<String, Object?> columna
            in await donde.rawQuery('PRAGMA table_info("$tabla")'))
          columna['name']! as String,
      ];
    }
    return tablas;
  }

  /// Las que van en un respaldo, o en una copia si [conAcceso].
  static Future<Map<String, List<String>>> queSalen(
    DatabaseExecutor donde, {
    required bool conAcceso,
  }) async =>
      (await de(donde))
        ..removeWhere((String tabla, _) =>
            soloDeEsteEquipo.contains(tabla) || (!conAcceso && deAcceso.contains(tabla)));

  /// Las filas de [tabla], de a pedazos y en el orden en que se escribieron.
  static Stream<List<Map<String, Object?>>> filas(DatabaseExecutor donde, String tabla) async* {
    int ultima = -1;
    while (true) {
      final List<Map<String, Object?>> tanda = await donde.rawQuery(
        'SELECT rowid AS fila_, * FROM "$tabla" WHERE rowid > ? ORDER BY rowid LIMIT $porTanda',
        <Object?>[ultima],
      );
      if (tanda.isEmpty) {
        return;
      }
      ultima = tanda.last['fila_']! as int;
      yield <Map<String, Object?>>[
        for (final Map<String, Object?> fila in tanda)
          Map<String, Object?>.of(fila)..remove('fila_'),
      ];
    }
  }

  static Future<int> cuantas(DatabaseExecutor donde, String tabla) async =>
      (await donde.rawQuery('SELECT COUNT(*) AS cuantas FROM "$tabla"')).first['cuantas']! as int;
}
