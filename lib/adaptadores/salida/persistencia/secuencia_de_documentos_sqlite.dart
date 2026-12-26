import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/estado_de_tramo.dart';
import '../../../nucleo/dominio/numeracion/numero_de_documento.dart';
import '../../../nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';

/// Las dos cuentas de números del equipo, sobre la base embebida.
class SecuenciaDeDocumentosSqlite implements SecuenciaDeDocumentos {
  const SecuenciaDeDocumentosSqlite(this._db);

  final Database _db;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    for (final SerieDeNumeracion serie in SerieDeNumeracion.values) {
      await donde.insert('secuencias', <String, Object?>{
        'serie': serie.clave,

        'ultimo_asignado': bloque.desde - 1,
      });
    }
  }

  /// Si hay una transacción abierta hay que pasarla.
  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async {
    final DatabaseExecutor donde = uow == null ? _db : uow.contexto as DatabaseExecutor;
    final BloqueDeNumeracion bloque = await _bloque(donde);
    final int ultimo = await _ultimoAsignado(donde, serie);
    return bloque.estadoTras(ultimo, await _usados(donde, serie, bloque, ultimo));
  }

  /// Lee y avanza en la misma transacción de [uow].
  @override
  Future<ResultadoDeNumeracion> siguiente(
      SerieDeNumeracion serie, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    final BloqueDeNumeracion bloque = await _bloque(donde);
    final int ultimo = await _ultimoAsignado(donde, serie);
    final Set<int> usados = await _usados(donde, serie, bloque, ultimo);

    if (bloque.estadoTras(ultimo, usados) is Agotado) {
      return TramoAgotadoDelTodo(
        'El bloque de numeración de este equipo se agotó: se emitieron los '
        '${bloque.capacidad} números del tramo $bloque. No se puede emitir hasta que '
        'quien da soporte lo resuelva.',
      );
    }

    final int asignado = bloque.siguienteTras(ultimo, usados);
    await donde.update(
      'secuencias',
      <String, Object?>{'ultimo_asignado': asignado},
      where: 'serie = ?',
      whereArgs: <Object?>[serie.clave],
    );

    return NumeroAsignado(
      numero: NumeroDeDocumento(serie: serie, valor: asignado),
      estado: bloque.estadoTras(asignado, usados),
    );
  }

  @override
  Future<void> adelantarHasta(
      SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    if (!(await _bloque(donde)).contiene(numero)) {
      throw const NumeroFueraDelTramo();
    }

    await _ultimoAsignado(donde, serie);
    await subir(donde, serie.clave, numero);
  }

  /// Sube la cuenta [clave] hasta [numero], y nunca la baja.
  static Future<void> subir(DatabaseExecutor donde, String clave, int numero) => donde.update(
        'secuencias',
        <String, Object?>{'ultimo_asignado': numero},
        where: 'serie = ? AND ultimo_asignado < ?',
        whereArgs: <Object?>[clave, numero],
      );

  /// Adelanta la cuenta [clave] cien números, por los que se hayan dado después del respaldo y ya
  /// nadie sepa.
  static Future<void> dejarSalto(DatabaseExecutor donde, String clave) async {
    final int hasta = (await _bloque(donde)).hasta;
    await donde.rawUpdate(
      'UPDATE secuencias SET ultimo_asignado = ultimo_asignado + MIN(100, (? - ultimo_asignado) / 2) '
      'WHERE serie = ? AND ultimo_asignado < ?',
      <Object?>[hasta, clave, hasta],
    );
  }

  /// Los números de [bloque] que ya están en la base más allá de [ultimo].
  static Future<Set<int>> _usados(
    DatabaseExecutor donde,
    SerieDeNumeracion serie,
    BloqueDeNumeracion bloque,
    int ultimo,
  ) async =>
      <int>{
        for (final Map<String, Object?> fila in await donde.query(
          'documentos',
          columns: <String>['numero'],
          where: 'serie = ? AND numero > ? AND numero <= ?',
          whereArgs: <Object?>[serie.clave, ultimo, bloque.hasta],
        ))
          fila['numero']! as int,
      };

  static Future<BloqueDeNumeracion> _bloque(DatabaseExecutor donde) async {
    final List<Map<String, Object?>> filas = await donde.query(
      'dispositivo',
      columns: <String>['bloque_desde', 'bloque_hasta'],
      limit: 1,
    );
    if (filas.isEmpty) {
      throw const DispositivoNoRegistrado();
    }
    return BloqueDeNumeracion(
      desde: filas.first['bloque_desde']! as int,
      hasta: filas.first['bloque_hasta']! as int,
    );
  }

  static Future<int> _ultimoAsignado(DatabaseExecutor donde, SerieDeNumeracion serie) async {
    final List<Map<String, Object?>> filas = await donde.query(
      'secuencias',
      columns: <String>['ultimo_asignado'],
      where: 'serie = ?',
      whereArgs: <Object?>[serie.clave],
      limit: 1,
    );
    if (filas.isEmpty) {
      throw const DispositivoNoRegistrado();
    }
    return filas.first['ultimo_asignado']! as int;
  }
}
