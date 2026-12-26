import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/aplicacion/puertos/salida/lector_de_la_base.dart';
import '../../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../../nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../../../nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'marca_de_tiempo.dart';
import 'tablas_del_esquema.dart';

/// Todo lo que hay en la base embebida, para respaldarlo.
class LectorDeLaBaseSqlite implements LectorDeLaBase {
  const LectorDeLaBaseSqlite(this._db, {required Reloj reloj}) : _reloj = reloj;

  final Database _db;
  final Reloj _reloj;

  /// En una sola transacción, para que una venta a medio leer no quede sin sus líneas.
  @override
  Future<ContenidoDeRespaldo> todo({required bool conAcceso}) =>
      _db.transaction((Transaction txn) async {
        final ContenidoDeRespaldo contenido =
            await leer(txn, momento: _reloj.momentoActual, conAcceso: conAcceso);
        if (contenido.equipo == null) {
          throw const DispositivoNoRegistrado();
        }
        return contenido;
      });

  /// Lo que hay en [donde], en la versión del esquema en que esté.
  static Future<ContenidoDeRespaldo> leer(
    DatabaseExecutor donde, {
    required DateTime momento,
    required bool conAcceso,
  }) async {
    final Map<String, List<Map<String, Object?>>> tablas = <String, List<Map<String, Object?>>>{};
    for (final String tabla
        in (await TablasDelEsquema.queSalen(donde, conAcceso: conAcceso)).keys) {
      tablas[tabla] = <Map<String, Object?>>[
        await for (final List<Map<String, Object?>> tanda in TablasDelEsquema.filas(donde, tabla))
          ...tanda,
      ];
    }
    final Map<String, Object?>? equipo = tablas['dispositivo']?.firstOrNull;
    return ContenidoDeRespaldo(
      esquema: (await donde.rawQuery('PRAGMA user_version')).first.values.first! as int,
      equipo: equipo == null ? null : EquipoDelNegocio.desdeClave(equipo['equipo']! as String),
      tramo: equipo == null
          ? null
          : BloqueDeNumeracion(
              desde: equipo['bloque_desde']! as int,
              hasta: equipo['bloque_hasta']! as int,
            ),

      momento: MarcaDeTiempo.aFechaObligatoria(MarcaDeTiempo.aEnteroObligatorio(momento)),
      conAcceso: conAcceso,
      tablas: tablas,
    );
  }
}
