import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/secuencia_de_clientes.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/cliente/codigo_cliente.dart';
import '../../../nucleo/dominio/cliente/resultado_de_codigo.dart';
import '../../../nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/estado_de_tramo.dart';
import '../../../nucleo/dominio/numeracion/resultado_de_numeracion.dart';

/// La cuenta de códigos de cliente del equipo, sobre la base embebida.
class SecuenciaDeClientesSqlite implements SecuenciaDeClientes {
  const SecuenciaDeClientesSqlite();

  /// Cómo se guarda esta cuenta en la tabla.
  static const String clave = 'cliente';

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    await donde.insert('secuencias', <String, Object?>{
      'serie': clave,

      'ultimo_asignado': bloque.desde - 1,
    });
  }

  /// Lee y avanza en la misma transacción de [uow].
  @override
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    final BloqueDeNumeracion bloque = await _bloque(donde);
    final int ultimo = await _ultimoAsignado(donde);
    final Set<int> usados = await _usados(donde, bloque, ultimo);

    if (bloque.estadoTras(ultimo, usados) is Agotado) {
      return TramoDeClientesAgotado(
        'El tramo de códigos de cliente de este equipo se agotó: se usaron los '
        '${bloque.capacidad} códigos del tramo $bloque. No se pueden registrar clientes '
        'nuevos hasta que quien da soporte lo resuelva.',
      );
    }

    final int asignado = bloque.siguienteTras(ultimo, usados);
    await donde.update(
      'secuencias',
      <String, Object?>{'ultimo_asignado': asignado},
      where: 'serie = ?',
      whereArgs: <Object?>[clave],
    );

    return CodigoAsignado(CodigoCliente(asignado));
  }

  /// Lo mismo que en `SecuenciaDeDocumentosSqlite`, para los códigos de cliente.
  static Future<Set<int>> _usados(
    DatabaseExecutor donde,
    BloqueDeNumeracion bloque,
    int ultimo,
  ) async =>
      <int>{
        for (final Map<String, Object?> fila in await donde.query(
          'clientes',
          columns: <String>['codigo'],
          where: 'codigo > ? AND codigo <= ?',
          whereArgs: <Object?>[ultimo, bloque.hasta],
        ))
          fila['codigo']! as int,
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

  static Future<int> _ultimoAsignado(DatabaseExecutor donde) async {
    final List<Map<String, Object?>> filas = await donde.query(
      'secuencias',
      columns: <String>['ultimo_asignado'],
      where: 'serie = ?',
      whereArgs: <Object?>[clave],
      limit: 1,
    );
    if (filas.isEmpty) {
      throw const DispositivoNoRegistrado();
    }
    return filas.first['ultimo_asignado']! as int;
  }
}
