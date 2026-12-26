import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'esquema.dart';
import 'lectura_de_comprobacion.dart';
import 'tablas_del_esquema.dart';

/// Arma una base nueva con el contenido de un respaldo, y la comprueba.
class ArmadoDeLaBase {
  const ArmadoDeLaBase._();

  /// La deja abierta en [ruta], en la versión de hoy.
  static Future<Database> armar(
    DatabaseFactory fabrica,
    String ruta,
    ContenidoDeRespaldo contenido, {
    required bool deAfuera,
  }) async {
    if (contenido.esquema > Esquema.version) {
      throw const RespaldoMasNuevo();
    }
    if (contenido.esquema < 1) {
      throw const RespaldoDanado();
    }
    Database? db;
    try {
      db = await fabrica.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          singleInstance: false,
          onCreate: (Database nueva, _) async {
            try {
              await Esquema.crear(nueva, contenido.esquema);
              await _poner(nueva, contenido);
              await Esquema.migrar(nueva, contenido.esquema, Esquema.version);
            } on Object catch (error) {
              throw _motivo(error);
            }
          },
        ),
      );
      await _comprobar(db, contenido);
      if (deAfuera) {
        await LecturaDeComprobacion(db).exigir();
      }
      return db;
    } on Object catch (error) {
      await db?.close();
      throw _motivo(error);
    }
  }

  static Object _motivo(Object error) => switch (error) {
        RespaldoRechazado() => error,

        DatabaseException() => const <int>{19, 20}.contains((error.getResultCode() ?? 0) & 0xff)
            ? const RespaldoDanado()
            : const RestauracionSinTerminar(),

        TypeError() || FormatException() || ArgumentError() => const RespaldoDanado(),
        _ => const RestauracionSinTerminar(),
      };

  static Future<void> _poner(Database db, ContenidoDeRespaldo contenido) async {
    final Map<String, List<String>> esperadas =
        await TablasDelEsquema.queSalen(db, conAcceso: contenido.conAcceso);
    if (contenido.tablas.length != esperadas.length ||
        !esperadas.keys.every(contenido.tablas.containsKey)) {
      throw const RespaldoDanado();
    }
    for (final MapEntry<String, List<String>> esperada in esperadas.entries) {
      final List<Map<String, Object?>> filas = contenido.tablas[esperada.key]!;
      for (int i = 0; i < filas.length; i += TablasDelEsquema.porTanda) {
        final Batch lote = db.batch();
        for (final Map<String, Object?> fila in filas.skip(i).take(TablasDelEsquema.porTanda)) {
          if (fila.length != esperada.value.length ||
              !esperada.value.every(fila.containsKey)) {
            throw const RespaldoDanado();
          }
          lote.insert(esperada.key, <String, Object?>{
            for (final String columna in esperada.value) columna: fila[columna],
          });
        }
        await lote.commit(noResult: true);
      }
    }
  }

  /// Una fila que cuelga de otra que no está no se rechaza.
  static Future<void> _comprobar(Database db, ContenidoDeRespaldo contenido) async {
    if (!await estaSana(db)) {
      throw const RespaldoDanado();
    }
    for (final MapEntry<String, int> tabla in contenido.filasPorTabla.entries) {
      final int hay = await TablasDelEsquema.cuantas(db, tabla.key);

      if (tabla.key == 'secuencias' ? hay < tabla.value : hay != tabla.value) {
        throw const RespaldoDanado();
      }
    }
  }

  static Future<bool> estaSana(DatabaseExecutor donde) async =>
      (await donde.rawQuery('PRAGMA quick_check(1)')).first.values.first == 'ok';
}
