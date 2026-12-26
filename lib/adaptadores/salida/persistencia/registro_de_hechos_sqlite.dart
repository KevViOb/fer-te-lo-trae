import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/registro_de_hechos.dart';
import '../../../nucleo/dominio/auditoria/hecho_asentado.dart';
import '../../../nucleo/dominio/caja/dia_contable.dart';
import '../../../nucleo/dominio/cliente/codigo_cliente.dart';
import '../../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../../../nucleo/seguridad/persona_del_negocio.dart';
import 'marca_de_tiempo.dart';

/// Lee la bitácora de la base embebida.
class RegistroDeHechosSqlite implements RegistroDeHechos {
  const RegistroDeHechosSqlite(this._db);

  final Database _db;

  /// Los caracteres que se traen de cada texto.
  static const int _tope = 200000;

  @override
  Future<List<HechoAsentado>> entre(
    DiaContable desde,
    DiaContable hasta, {
    required bool soloCambios,
  }) async {
    final (int primero, int fin) = MarcaDeTiempo.rangoLocalDe(desde, hasta);

    final String deEsosTipos = soloCambios
        ? 'AND (tipo IN (${List<String>.filled(tiposDeCambio.length, '?').join(', ')}) '
            'OR autor_id = ?) '
        : '';

    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT id, momento, autor_id, tipo, substr(detalle, 1, $_tope) AS detalle, equipo, '
      '(valor_anterior IS NOT NULL OR valor_nuevo IS NOT NULL) AS tiene_valores '
      'FROM bitacora WHERE momento >= ? AND momento < ? $deEsosTipos'
      'ORDER BY momento DESC, rowid DESC',
      <Object?>[
        primero,
        fin,
        if (soloCambios) ...<Object?>[...tiposDeCambio, PersonaDelNegocio.soporte.id],
      ],
    );
    return filas.map(_hechoDesde).toList();
  }

  @override
  Future<ValoresDelHecho?> valoresDe(String id) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT substr(valor_anterior, 1, $_tope) AS antes, substr(valor_nuevo, 1, $_tope) AS despues '
      'FROM bitacora WHERE id = ?',
      <Object?>[id],
    );
    final Map<String, Object?>? fila = filas.firstOrNull;
    return fila == null
        ? null
        : (antes: fila['antes'] as String?, despues: fila['despues'] as String?);
  }

  @override
  Future<Map<String, String>> nombresDePersonas(Set<String> ids) async {
    if (ids.isEmpty) {
      return <String, String>{};
    }
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT id, nombre FROM usuarios WHERE id IN (${List<String>.filled(ids.length, '?').join(', ')})',
      ids.toList(),
    );
    return <String, String>{
      for (final Map<String, Object?> fila in filas) fila['id']! as String: fila['nombre']! as String,
    };
  }

  @override
  Future<Map<String, String>> nombresDeClientes(Set<String> codigos) async {
    if (codigos.isEmpty) {
      return <String, String>{};
    }

    final List<Map<String, Object?>> filas =
        await _db.rawQuery('SELECT codigo, nombre FROM clientes');
    return <String, String>{
      for (final Map<String, Object?> fila in filas)
        if (codigos.contains(CodigoCliente(fila['codigo']! as int).presentado))
          CodigoCliente(fila['codigo']! as int).presentado: fila['nombre']! as String,
    };
  }

  static HechoAsentado _hechoDesde(Map<String, Object?> fila) {
    final String? equipo = fila['equipo'] as String?;
    return HechoAsentado(
      id: fila['id']! as String,
      momento: MarcaDeTiempo.aFechaObligatoria(fila['momento']!),
      tipo: fila['tipo']! as String,
      detalle: fila['detalle']! as String,
      idAutor: fila['autor_id'] as String?,
      equipo: equipo == null ? null : EquipoDelNegocio.desdeClave(equipo),
      tieneValores: fila['tiene_valores'] == 1,
    );
  }
}
