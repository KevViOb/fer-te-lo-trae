import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import '../../../nucleo/seguridad/persona_del_negocio.dart';
import '../../../nucleo/seguridad/rol.dart';
import '../../../nucleo/seguridad/usuario.dart';
import 'columnas_de_credencial.dart';
import 'fallo_sin_datos.dart';
import 'marca_de_tiempo.dart';
import 'repositorio_ingreso_sqlite.dart';

/// `RepositorioUsuarios` sobre la base embebida.
class RepositorioUsuariosSqlite implements RepositorioUsuarios {
  const RepositorioUsuariosSqlite(this._db);

  final Database _db;

  /// Se comparan las filas acá y no en el `WHERE`.
  @override
  Future<Usuario?> porNombre(String nombre) async {
    for (final Usuario usuario in await todos()) {
      if (usuario.seLlama(nombre)) {
        return usuario;
      }
    }
    return null;
  }

  @override
  Future<Usuario?> porId(String id) => _uno('id = ?', <Object?>[id]);

  /// Hay uno solo, y lo impone la base desde la versión 15 del esquema.
  @override
  Future<Usuario?> propietario() => _uno('rol = ?', <Object?>[Rol.propietario.name]);

  @override
  Future<List<Usuario>> todos() async =>
      (await _db.query('usuarios')).map(_aUsuario).toList();

  @override
  Future<void> crear(Usuario usuario, UnidadDeTrabajo uow) async {
    if (usuario.esDeSoporte) {
      throw const UsuarioDeSoporte();
    }
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    await FalloSinDatos.de(() async {
      try {
        await donde.insert('usuarios', _aFila(usuario));
      } on DatabaseException catch (e) {
        if (e.isUniqueConstraintError()) {
          throw UsuarioRepetido(usuario.id);
        }
        rethrow;
      }
    });
  }

  @override
  Future<void> cambiarCredencial(Usuario usuario, UnidadDeTrabajo uow, {List<int>? hashLeido}) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    final int tocadas = await FalloSinDatos.de(() => donde.update(
          'usuarios',
          <String, Object?>{
            ...ColumnasDeCredencial.desde(usuario.credencial),
            ..._bloqueo(usuario),
          },
          where: hashLeido == null ? 'id = ?' : 'id = ? AND ${ColumnasDeCredencial.elHashEs}',
          whereArgs: <Object?>[
            usuario.id,
            if (hashLeido != null) ColumnasDeCredencial.hexadecimal(hashLeido),
          ],
        ));
    if (tocadas != 1) {
      throw hashLeido == null ? UsuarioInexistente(usuario.id) : CredencialQueCambio(usuario.id);
    }
    await RepositorioIngresoSqlite.apagarEn(donde, usuario.id);
  }

  @override
  Future<int> cantidad() async {
    final List<Map<String, Object?>> filas =
        await _db.rawQuery('SELECT COUNT(*) AS total FROM usuarios');
    return (filas.first['total'] as int?) ?? 0;
  }

  @override
  Future<DateTime?> altaDelPropietario({required DateTime hasta}) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT MAX(momento) AS desde FROM bitacora WHERE tipo = ? AND autor_id = ? '
      'AND momento <= ? AND equipo = (SELECT equipo FROM dispositivo LIMIT 1)',
      <Object?>[AsientoDeUsuarios.creado, PersonaDelNegocio.propietario.id, MarcaDeTiempo.aEntero(hasta)],
    );
    return MarcaDeTiempo.aFecha(filas.first['desde'] as int?);
  }

  /// Se llama en cada inicio de sesión, así que lo que haga acá ocurre todo el tiempo.
  @override
  Future<void> anotarIntentos(Usuario usuario) => _actualizarSiEsLaLeida(
        usuario.id,
        _bloqueo(usuario),
        hashLeido: usuario.credencial.hash,
      );

  @override
  Future<void> reparametrizar(Usuario usuario, {required List<int> hashLeido}) =>
      _actualizarSiEsLaLeida(
        usuario.id,
        <String, Object?>{...ColumnasDeCredencial.desde(usuario.credencial), ..._bloqueo(usuario)},
        hashLeido: hashLeido,
      );

  /// Escribe solo si la credencial sigue siendo la que se leyó, y cuenta las filas.
  Future<void> _actualizarSiEsLaLeida(
    String id,
    Map<String, Object?> valores, {
    required List<int> hashLeido,
  }) async {
    final int tocadas = await FalloSinDatos.de(() => _db.update(
          'usuarios',
          valores,
          where: 'id = ? AND ${ColumnasDeCredencial.elHashEs}',
          whereArgs: <Object?>[id, ColumnasDeCredencial.hexadecimal(hashLeido)],
        ));
    if (tocadas != 1) {
      throw CredencialQueCambio(id);
    }
  }

  static Map<String, Object?> _bloqueo(Usuario usuario) => <String, Object?>{
        'intentos_fallidos': usuario.intentosFallidos,
        'bloqueado_hasta': MarcaDeTiempo.aEntero(usuario.bloqueadoHasta),
      };

  Map<String, Object?> _aFila(Usuario usuario) {
    return <String, Object?>{
        'id': usuario.id,
        'nombre': usuario.nombre,
        'rol': usuario.rol.name,
        ...ColumnasDeCredencial.desde(usuario.credencial),
        ..._bloqueo(usuario),
    };
  }

  Future<Usuario?> _uno(String donde, List<Object?> argumentos) async {
    final List<Map<String, Object?>> filas = await _db.query(
      'usuarios',
      where: donde,
      whereArgs: argumentos,
      limit: 1,
    );
    if (filas.isEmpty) {
      return null;
    }
    return _aUsuario(filas.first);
  }

  Usuario _aUsuario(Map<String, Object?> fila) {
    return Usuario(
      id: fila['id']! as String,
      nombre: fila['nombre']! as String,
      rol: Rol.values.byName(fila['rol']! as String),
      credencial: ColumnasDeCredencial.leer(fila),
      intentosFallidos: fila['intentos_fallidos']! as int,

      bloqueadoHasta: MarcaDeTiempo.aFecha(fila['bloqueado_hasta']),
    );
  }
}
