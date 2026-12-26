import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/seguridad/recuperacion.dart';
import 'columnas_de_credencial.dart';
import 'fallo_sin_datos.dart';
import 'marca_de_tiempo.dart';

/// `RepositorioRecuperacion` sobre la base embebida.
class RepositorioRecuperacionSqlite implements RepositorioRecuperacion {
  const RepositorioRecuperacionSqlite(this._db);

  final Database _db;

  @override
  Future<Recuperacion?> vigente() async {
    final List<Map<String, Object?>> filas = await _db.query('recuperacion', limit: 1);
    if (filas.isEmpty) {
      return null;
    }
    final Map<String, Object?> fila = filas.single;
    return Recuperacion(
      credencial: ColumnasDeCredencial.leer(fila),
      creadaEn: MarcaDeTiempo.aFechaObligatoria(fila['creada_en']!),
      intentosFallidos: fila['intentos_fallidos']! as int,
      bloqueadoHasta: MarcaDeTiempo.aFecha(fila['bloqueado_hasta']),
    );
  }

  @override
  Future<void> iniciar(Recuperacion recuperacion, UnidadDeTrabajo uow) =>
      FalloSinDatos.de(() async {
        final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
        try {
          await donde.insert(
            'recuperacion',
            <String, Object?>{'unico': 1, ..._aFila(recuperacion)},
          );
        } on DatabaseException catch (e) {
          if (e.isUniqueConstraintError()) {
            throw const RecuperacionQueCambio();
          }
          rethrow;
        }
      });

  @override
  Future<void> anotarIntento(Recuperacion recuperacion, UnidadDeTrabajo uow) => _escribir(
        <String, Object?>{
          'intentos_fallidos': recuperacion.intentosFallidos,
          'bloqueado_hasta': MarcaDeTiempo.aEntero(recuperacion.bloqueadoHasta),
        },
        hashLeido: recuperacion.credencial.hash,
        uow: uow,
      );

  @override
  Future<void> reemplazar({
    required List<int> hashLeido,
    required Recuperacion nueva,
    required UnidadDeTrabajo uow,
  }) =>
      _escribir(_aFila(nueva), hashLeido: hashLeido, uow: uow);

  /// Escribe solo si la vigente sigue siendo la que se leyó, y cuenta las filas.
  static Future<void> _escribir(
    Map<String, Object?> valores, {
    required List<int> hashLeido,
    required UnidadDeTrabajo uow,
  }) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    final int tocadas = await FalloSinDatos.de(() => donde.update(
          'recuperacion',
          valores,
          where: ColumnasDeCredencial.elHashEs,
          whereArgs: <Object?>[ColumnasDeCredencial.hexadecimal(hashLeido)],
        ));
    if (tocadas != 1) {
      throw const RecuperacionQueCambio();
    }
  }

  static Map<String, Object?> _aFila(Recuperacion recuperacion) => <String, Object?>{
        ...ColumnasDeCredencial.desde(recuperacion.credencial),
        'intentos_fallidos': recuperacion.intentosFallidos,
        'bloqueado_hasta': MarcaDeTiempo.aEntero(recuperacion.bloqueadoHasta),
        'creada_en': MarcaDeTiempo.aEnteroObligatorio(recuperacion.creadaEn),
      };
}
