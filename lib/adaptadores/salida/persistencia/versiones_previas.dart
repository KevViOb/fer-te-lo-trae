import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import 'marca_de_tiempo.dart';

/// El único lugar que escribe y lee las columnas `versiones_previas`.
class VersionesPrevias {
  const VersionesPrevias._();

  /// De lo que trae la columna a las marcas, en UTC.
  static Set<DateTime> leer(Object? columna) => <DateTime>{
        if (columna != null)
          for (final Object? marca in jsonDecode(columna as String) as List<Object?>)
            MarcaDeTiempo.aFechaObligatoria(marca!),
      };

  /// De las marcas a la columna.
  static String? escribir(Iterable<DateTime> marcas) {
    if (marcas.isEmpty) {
      return null;
    }
    return jsonEncode(marcas.map(MarcaDeTiempo.aEnteroObligatorio).toSet().toList()..sort());
  }

  /// Lo que hay que escribir en la fila [id] cuando su versión [reemplazada] deja de ser la actual.
  static Future<String?> sumando(
    DateTime reemplazada, {
    required String tabla,
    required String id,
    required DatabaseExecutor donde,
  }) async {
    final List<Map<String, Object?>> filas = await donde.query(
      tabla,
      columns: <String>['versiones_previas'],
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return escribir(<DateTime>{
      for (final Map<String, Object?> fila in filas) ...leer(fila['versiones_previas']),
      reemplazada,
    });
  }
}
