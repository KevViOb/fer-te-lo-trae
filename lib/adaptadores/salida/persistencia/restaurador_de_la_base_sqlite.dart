import 'dart:math';

import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import '../../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import '../../../nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'armado_de_la_base.dart';
import 'bitacora_sqlite.dart';
import 'secuencia_de_clientes_sqlite.dart';
import 'secuencia_de_documentos_sqlite.dart';
import 'tablas_del_esquema.dart';

/// Pone un respaldo en la base de un equipo vacío.
class RestauradorDeLaBaseSqlite implements RestauradorDeLaBase {
  /// [fabrica] arma la base aparte, en memoria.
  const RestauradorDeLaBaseSqlite(this._db, {required DatabaseFactory fabrica}) : _fabrica = fabrica;

  final Database _db;
  final DatabaseFactory _fabrica;

  /// Lo que es de este equipo y no del respaldo.
  static const Set<String> _delEquipo = <String>{
    ...TablasDelEsquema.deAcceso,
    ...TablasDelEsquema.soloDeEsteEquipo,
    'dispositivo',
    'secuencias',
  };

  @override
  Future<bool> estaVacia() => _vacia(_db);

  static Future<bool> _vacia(DatabaseExecutor donde) async =>
      (await donde.rawQuery(
        'SELECT EXISTS (SELECT 1 FROM documentos) OR EXISTS (SELECT 1 FROM clientes) AS hay',
      ))
          .first['hay'] ==
      0;

  @override
  Future<void> comprobar(ContenidoDeRespaldo contenido) async =>
      (await _armarAparte(contenido)).close();

  Future<Database> _armarAparte(ContenidoDeRespaldo contenido) =>
      ArmadoDeLaBase.armar(_fabrica, inMemoryDatabasePath, contenido, deAfuera: true);

  @override
  Future<void> ponerEnBaseVacia(
    ContenidoDeRespaldo contenido, {
    required AsientoBitacora asiento,
    required bool sinUsuarios,
  }) async {
    final Database aparte = await _armarAparte(contenido);
    try {
      await _db.transaction((Transaction txn) async {
        final List<Map<String, Object?>> equipo = await txn.query('dispositivo', limit: 1);
        if (equipo.isEmpty) {
          throw const DispositivoNoRegistrado();
        }

        if (!await _vacia(txn)) {
          throw const EquipoConDatos();
        }
        if (sinUsuarios && await TablasDelEsquema.cuantas(txn, 'usuarios') > 0) {
          throw const HayUsuarios();
        }
        for (final String tabla in (await TablasDelEsquema.de(aparte)).keys) {
          if (!_delEquipo.contains(tabla)) {
            await _copiar(aparte, txn, tabla);
          }
        }
        await _seguirLaNumeracion(txn, aparte, contenido, equipo.single);
        await BitacoraSqlite.insertarPropio(txn, asiento);
      });
    } on DatabaseException {
      throw const RestauracionSinTerminar();
    } finally {
      await aparte.close();
    }
  }

  static Future<void> _copiar(Database desde, Transaction hacia, String tabla) async {
    final Set<Object?> repetidos = tabla == 'bitacora'
        ? <Object?>{
            for (final Map<String, Object?> fila
                in await hacia.query('bitacora', columns: <String>['id']))
              fila['id'],
          }
        : const <Object?>{};
    await for (final List<Map<String, Object?>> tanda in TablasDelEsquema.filas(desde, tabla)) {
      final Batch lote = hacia.batch();
      for (final Map<String, Object?> fila in tanda) {
        if (!repetidos.contains(fila['id'])) {
          lote.insert(tabla, fila);
        }
      }
      await lote.commit(noResult: true);
    }
  }

  /// Cada cuenta sigue desde el número más alto que el respaldo tenga del tramo de este equipo.
  static Future<void> _seguirLaNumeracion(
    Transaction txn,
    Database aparte,
    ContenidoDeRespaldo contenido,
    Map<String, Object?> equipo,
  ) async {
    final bool esElMismo = contenido.equipo?.clave == equipo['equipo'];
    final List<(int, int)> tramos = <(int, int)>[
      (equipo['bloque_desde']! as int, equipo['bloque_hasta']! as int),
      if (esElMismo) (contenido.tramo!.desde, contenido.tramo!.hasta),
    ];

    Future<void> seguir(String clave, String consulta, [Object? serie]) async {
      for (final (int desde, int hasta) in tramos) {
        final Object? mayor = (await txn.rawQuery(
          consulta,
          <Object?>[desde, hasta, ?serie],
        ))
            .first['mayor'];
        if (mayor is int) {
          await SecuenciaDeDocumentosSqlite.subir(txn, clave, mayor);
        }
      }
      if (esElMismo) {
        for (final Map<String, Object?> cuenta in await aparte
            .query('secuencias', where: 'serie = ?', whereArgs: <Object?>[clave])) {
          await SecuenciaDeDocumentosSqlite.subir(
            txn,
            clave,
            min(cuenta['ultimo_asignado']! as int, contenido.tramo!.hasta),
          );
        }
      }
    }

    for (final SerieDeNumeracion serie in SerieDeNumeracion.values) {
      await seguir(
        serie.clave,
        'SELECT MAX(numero) AS mayor FROM documentos WHERE numero BETWEEN ? AND ? AND serie = ?',
        serie.clave,
      );
    }
    await seguir(
      SecuenciaDeClientesSqlite.clave,
      'SELECT MAX(codigo) AS mayor FROM clientes WHERE codigo BETWEEN ? AND ?',
    );
    await SecuenciaDeDocumentosSqlite.dejarSalto(txn, SecuenciaDeClientesSqlite.clave);
  }
}
