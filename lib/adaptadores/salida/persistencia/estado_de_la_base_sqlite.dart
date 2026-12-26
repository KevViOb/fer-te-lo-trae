import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/estado_del_equipo.dart';
import '../../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import '../../../nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'armado_de_la_base.dart';
import 'marca_de_tiempo.dart';
import 'secuencia_de_clientes_sqlite.dart';

/// `EstadoDeLaBase` sobre la base embebida.
class EstadoDeLaBaseSqlite implements EstadoDeLaBase {
  const EstadoDeLaBaseSqlite(this._db);

  final Database _db;

  @override
  Future<int> version() => _numero('PRAGMA user_version');

  /// Una que no se deja ni revisar tampoco está sana.
  @override
  Future<bool> estaSana() async {
    try {
      return await ArmadoDeLaBase.estaSana(_db);
    } on DatabaseException {
      return false;
    }
  }

  @override
  Future<int> bytes() async =>
      await _numero('PRAGMA page_count') * await _numero('PRAGMA page_size');

  @override
  Future<CuantosHay> cuantosHay() async {
    final Map<String, Object?> fila = (await _db.rawQuery(
      'SELECT '
      '(SELECT COUNT(*) FROM documentos WHERE serie = ?) AS facturas, '
      '(SELECT COUNT(*) FROM documentos WHERE serie = ?) AS cotizaciones, '
      '(SELECT COUNT(*) FROM clientes) AS clientes, '
      '(SELECT COUNT(*) FROM cuentas_por_cobrar) AS cuentas, '
      '(SELECT COUNT(*) FROM abonos) AS abonos, '
      '(SELECT COUNT(*) FROM anulaciones) AS anulaciones, '
      '(SELECT COUNT(*) FROM usuarios) AS usuarios, '
      '(SELECT COUNT(*) FROM bitacora) AS asientos',
      <Object?>[SerieDeNumeracion.facturas.clave, SerieDeNumeracion.cotizaciones.clave],
    ))
        .single;
    int de(String que) => fila[que]! as int;
    return CuantosHay(
      facturas: de('facturas'),
      cotizaciones: de('cotizaciones'),
      clientes: de('clientes'),
      cuentas: de('cuentas'),
      abonos: de('abonos'),
      anulaciones: de('anulaciones'),
      usuarios: de('usuarios'),
      asientos: de('asientos'),
    );
  }

  @override
  Future<NumeracionDelEquipo?> numeracion() async {
    final Map<String, Object?>? equipo =
        (await _db.query('dispositivo', limit: 1)).firstOrNull;
    if (equipo == null) {
      return null;
    }
    final Map<Object?, Object?> ultimos = <Object?, Object?>{
      for (final Map<String, Object?> fila in await _db.query('secuencias'))
        fila['serie']: fila['ultimo_asignado'],
    };
    return NumeracionDelEquipo(
      equipo: EquipoDelNegocio.desdeClave(equipo['equipo']! as String),
      tramo: BloqueDeNumeracion(
        desde: equipo['bloque_desde']! as int,
        hasta: equipo['bloque_hasta']! as int,
      ),
      ultimaFactura: ultimos[SerieDeNumeracion.facturas.clave]! as int,
      ultimaCotizacion: ultimos[SerieDeNumeracion.cotizaciones.clave]! as int,
      ultimoCliente: ultimos[SecuenciaDeClientesSqlite.clave]! as int,
    );
  }

  /// Solo las de este equipo.
  @override
  Future<DateTime?> ultimaSincronizacion() async => MarcaDeTiempo.aFecha(
        (await _db.rawQuery(
          'SELECT MAX(momento) AS ultima FROM bitacora '
          'WHERE tipo = ? AND equipo = (SELECT equipo FROM dispositivo LIMIT 1)',
          <Object?>[AsientoDeSincronizacion.datosPasados],
        ))
            .single['ultima'],
      );

  Future<int> _numero(String consulta) async =>
      (await _db.rawQuery(consulta)).single.values.single! as int;
}
