import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/estado_de_respaldos.dart';
import '../../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import '../../../nucleo/seguridad/rol.dart';
import 'marca_de_tiempo.dart';

/// El último respaldo y el aviso, sacados de la bitácora.
class EstadoDeRespaldosSqlite implements EstadoDeRespaldos {
  const EstadoDeRespaldosSqlite(this._db);

  final Database _db;

  static const String _deEsteEquipo = 'equipo = (SELECT equipo FROM dispositivo LIMIT 1)';

  @override
  Future<ResumenDeRespaldos> resumen() async {
    final Map<String, Object?> fila = (await _db.rawQuery(
      'SELECT '
      '(SELECT MAX(momento) FROM bitacora WHERE $_deEsteEquipo AND tipo = ?) AS guardado, '
      '(SELECT MAX(rowid) FROM bitacora WHERE $_deEsteEquipo AND tipo IN (?, ?, ?)) AS desde, '
      '(SELECT MAX(rowid) FROM bitacora WHERE $_deEsteEquipo AND tipo IN (?, ?)) AS resuelto, '
      '(SELECT MAX(rowid) FROM bitacora WHERE $_deEsteEquipo AND tipo IN (?, ?)) AS copia, '
      '(SELECT MAX(rowid) FROM bitacora WHERE $_deEsteEquipo AND tipo IN (?, ?, ?)) AS puesto, '

      '(SELECT COUNT(*) FROM bitacora WHERE $_deEsteEquipo AND tipo = ? '
      'AND autor_id IN (SELECT id FROM usuarios WHERE rol = ?) '
      'AND rowid > (SELECT MAX(rowid) FROM bitacora WHERE $_deEsteEquipo AND tipo IN (?, ?))) '
      'AS ingresos',
      <Object?>[
        AsientoDeRespaldo.guardado,
        AsientoDeInstalacion.dispositivoRegistrado,
        AsientoDeRespaldo.restaurado,
        AsientoDeRespaldo.baseRecuperada,
        AsientoDeSincronizacion.datosPasados,
        AsientoDeInstalacion.equipoNuevo,
        AsientoDeRespaldo.restaurado,
        AsientoDeRespaldo.baseRecuperada,
        AsientoDeRespaldo.numeracionAjustada,
        AsientoDeSincronizacion.datosPasados,
        AsientoDeInstalacion.equipoNuevo,
        AsientoDeSeguridad.sesionIniciada,
        Rol.propietario.name,
        AsientoDeRespaldo.restaurado,
        AsientoDeRespaldo.baseRecuperada,
      ],
    ))
        .single;

    final int? desde = fila['desde'] as int?;
    final int? resuelto = fila['resuelto'] as int?;
    final int? copia = fila['copia'] as int?;
    final int? puesto = fila['puesto'] as int?;
    return ResumenDeRespaldos(
      ultimoSacado: MarcaDeTiempo.aFecha(fila['guardado']),
      avisoPendiente: desde != null && (resuelto == null || desde > resuelto),

      faltaElUltimoNumero: copia != null &&
          (puesto == null || copia > puesto) &&
          (fila['ingresos']! as int) <= 1,
    );
  }
}
