import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_ingreso.dart';
import '../../../nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/seguridad/ingreso_con_el_equipo.dart';
import '../../../nucleo/seguridad/usuario.dart';
import 'columnas_de_credencial.dart';
import 'fallo_sin_datos.dart';
import 'marca_de_tiempo.dart';

/// `RepositorioIngreso` sobre la base embebida.
class RepositorioIngresoSqlite implements RepositorioIngreso {
  const RepositorioIngresoSqlite(this._db);

  final Database _db;

  @override
  Future<IngresoGuardado> guardado() async {
    final Map<String, Object?>? fila =
        (await FalloSinDatos.de(() => _db.query('ingreso', limit: 1))).firstOrNull;
    if (fila == null) {
      return (ultimo: null, conElEquipo: null);
    }
    final String? conElEquipo = fila['con_equipo_id'] as String?;
    return (
      ultimo: fila['ultimo_usuario_id'] as String?,
      conElEquipo: conElEquipo == null
          ? null
          : IngresoConElEquipo(
              idUsuario: conElEquipo,
              contrasenaEn: MarcaDeTiempo.aFechaObligatoria(fila['contrasena_en']!),
            ),
    );
  }

  /// La fecha va en la misma sentencia que mira quién lo tiene.
  @override
  Future<void> recordar(String idUsuario, {DateTime? contrasenaEn}) async {
    await _ponerLaFila(_db);
    await FalloSinDatos.de(
      () => contrasenaEn == null
          ? _db.update('ingreso', <String, Object?>{'ultimo_usuario_id': idUsuario})
          : _db.rawUpdate(
              'UPDATE ingreso SET ultimo_usuario_id = ?, '
              'contrasena_en = CASE WHEN con_equipo_id = ? THEN ? ELSE contrasena_en END',
              <Object?>[idUsuario, idUsuario, MarcaDeTiempo.aEnteroObligatorio(contrasenaEn)],
            ),
    );
  }

  /// Vacía y solo si falta.
  static Future<void> _ponerLaFila(DatabaseExecutor donde) => FalloSinDatos.de(
        () => donde.insert('ingreso', <String, Object?>{'unico': 1},
            conflictAlgorithm: ConflictAlgorithm.ignore),
      );

  @override
  Future<void> activar(Usuario usuario, DateTime contrasenaEn, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    await _ponerLaFila(donde);
    final int tocadas = await FalloSinDatos.de(
      () => donde.update(
        'ingreso',
        <String, Object?>{
          'con_equipo_id': usuario.id,
          'contrasena_en': MarcaDeTiempo.aEnteroObligatorio(contrasenaEn),
        },
        where: 'EXISTS (SELECT 1 FROM usuarios WHERE id = ? AND ${ColumnasDeCredencial.elHashEs})',
        whereArgs: <Object?>[
          usuario.id,
          ColumnasDeCredencial.hexadecimal(usuario.credencial.hash),
        ],
      ),
    );
    if (tocadas != 1) {
      throw CredencialQueCambio(usuario.id);
    }
  }

  /// Con la fecha más vieja que hay.
  @override
  Future<void> exigirContrasena(String idUsuario) => FalloSinDatos.de(
        () => _db.update('ingreso', <String, Object?>{'contrasena_en': 0},
            where: 'con_equipo_id = ?', whereArgs: <Object?>[idUsuario]),
      );

  @override
  Future<bool> apagar(String idUsuario, UnidadDeTrabajo uow) =>
      apagarEn(uow.contexto as DatabaseExecutor, idUsuario);

  /// También lo usa `RepositorioUsuariosSqlite` al cambiar una contraseña.
  static Future<bool> apagarEn(DatabaseExecutor donde, String idUsuario) async =>
      await FalloSinDatos.de(() => donde.update(
            'ingreso',
            <String, Object?>{'con_equipo_id': null, 'contrasena_en': null},
            where: 'con_equipo_id = ?',
            whereArgs: <Object?>[idUsuario],
          )) ==
      1;
}
