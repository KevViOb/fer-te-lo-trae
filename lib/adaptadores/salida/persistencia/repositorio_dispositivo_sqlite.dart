import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_dispositivo.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/dispositivo.dart';
import '../../../nucleo/dominio/numeracion/equipo_del_negocio.dart';

/// `RepositorioDispositivo` sobre la base embebida.
class RepositorioDispositivoSqlite implements RepositorioDispositivo {
  const RepositorioDispositivoSqlite(this._db);

  final Database _db;

  @override
  Future<Dispositivo?> registrado() async {
    final List<Map<String, Object?>> filas = await _db.query('dispositivo', limit: 1);
    if (filas.isEmpty) {
      return null;
    }
    return _desdeFila(filas.first);
  }

  @override
  Future<void> registrar(Dispositivo dispositivo, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    await donde.insert('dispositivo', <String, Object?>{
      'id': dispositivo.id,
      'unico': 1,
      'equipo': dispositivo.equipo.clave,
      'bloque_desde': dispositivo.bloque.desde,
      'bloque_hasta': dispositivo.bloque.hasta,
    });
  }

  /// El tramo se lee de las columnas, no se deduce de [EquipoDelNegocio].
  static Dispositivo _desdeFila(Map<String, Object?> fila) => Dispositivo(
        id: fila['id']! as String,
        equipo: EquipoDelNegocio.desdeClave(fila['equipo']! as String),
        bloque: BloqueDeNumeracion(
          desde: fila['bloque_desde']! as int,
          hasta: fila['bloque_hasta']! as int,
        ),
      );
}
