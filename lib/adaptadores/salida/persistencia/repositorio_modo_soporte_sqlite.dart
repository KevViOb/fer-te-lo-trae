import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_modo_soporte.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/seguridad/modo_soporte.dart';
import 'columnas_de_credencial.dart';
import 'fallo_sin_datos.dart';
import 'marca_de_tiempo.dart';

/// `RepositorioModoSoporte` sobre la base embebida.
class RepositorioModoSoporteSqlite implements RepositorioModoSoporte {
  const RepositorioModoSoporteSqlite(this._db);

  final Database _db;

  @override
  Future<ModoSoporte?> guardado() async {
    final Map<String, Object?>? fila =
        (await FalloSinDatos.de(() => _db.query('modo_soporte', limit: 1))).firstOrNull;
    return fila == null
        ? null
        : ModoSoporte(
            credencial: ColumnasDeCredencial.leer(fila),
            activadoEn: MarcaDeTiempo.aFechaObligatoria(fila['activado_en']!),
            venceEn: MarcaDeTiempo.aFechaObligatoria(fila['vence_en']!),
            vistoEn: MarcaDeTiempo.aFechaObligatoria(fila['visto_en']!),
            intentosFallidos: fila['intentos_fallidos']! as int,
            bloqueadoHasta: MarcaDeTiempo.aFecha(fila['bloqueado_hasta']),
          );
  }

  @override
  Future<void> poner(ModoSoporte modo, UnidadDeTrabajo uow) => FalloSinDatos.de(
        () => (uow.contexto as DatabaseExecutor).insert(
          'modo_soporte',
          <String, Object?>{
            'unico': 1,
            ...ColumnasDeCredencial.desde(modo.credencial),
            'activado_en': MarcaDeTiempo.aEnteroObligatorio(modo.activadoEn),
            'vence_en': MarcaDeTiempo.aEnteroObligatorio(modo.venceEn),
            'visto_en': MarcaDeTiempo.aEnteroObligatorio(modo.vistoEn),
            'intentos_fallidos': modo.intentosFallidos,
            'bloqueado_hasta': MarcaDeTiempo.aEntero(modo.bloqueadoHasta),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        ),
      );

  @override
  Future<void> anotarVisto(ModoSoporte leido, DateTime ahora) => _exigirUna(
        () => _db.rawUpdate(
          'UPDATE modo_soporte SET visto_en = MAX(visto_en, ?) '
          'WHERE ${ColumnasDeCredencial.elHashEs}',
          <Object?>[MarcaDeTiempo.aEnteroObligatorio(ahora), _hashDe(leido)],
        ),
      );

  @override
  Future<void> anotarIntentos(
    ModoSoporte leido,
    UnidadDeTrabajo uow, {
    required int intentosFallidos,
    DateTime? bloqueadoHasta,
  }) =>
      _exigirUna(
        () => (uow.contexto as DatabaseExecutor).update(
          'modo_soporte',
          <String, Object?>{
            'intentos_fallidos': intentosFallidos,
            'bloqueado_hasta': MarcaDeTiempo.aEntero(bloqueadoHasta),
          },
          where: '${ColumnasDeCredencial.elHashEs} AND intentos_fallidos = ?',
          whereArgs: <Object?>[_hashDe(leido), leido.intentosFallidos],
        ),
      );

  @override
  Future<void> borrar(ModoSoporte leido, UnidadDeTrabajo uow) => _exigirUna(
        () => (uow.contexto as DatabaseExecutor).delete(
          'modo_soporte',
          where: ColumnasDeCredencial.elHashEs,
          whereArgs: <Object?>[_hashDe(leido)],
        ),
      );

  static String _hashDe(ModoSoporte modo) =>
      ColumnasDeCredencial.hexadecimal(modo.credencial.hash);

  static Future<void> _exigirUna(Future<int> Function() escribir) async {
    if (await FalloSinDatos.de(escribir) != 1) {
      throw const ModoSoporteQueCambio();
    }
  }
}
