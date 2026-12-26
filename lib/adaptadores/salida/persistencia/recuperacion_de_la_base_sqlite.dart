import 'dart:io';

import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/base_apartada.dart';
import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../../nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import '../../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'archivos_de_la_base.dart';
import 'armado_de_la_base.dart';
import 'bitacora_sqlite.dart';
import 'esquema.dart';
import 'mirada_de_la_base.dart';
import 'secuencia_de_clientes_sqlite.dart';
import 'secuencia_de_documentos_sqlite.dart';

/// Recupera la base desde una copia, o la aparta.
class RecuperacionDeLaBaseSqlite implements RecuperacionDeLaBase {
  RecuperacionDeLaBaseSqlite({
    required String ruta,
    required DatabaseFactory fabrica,
    required Reloj reloj,
    Future<void> Function(Duration) esperar = Future<void>.delayed,
  })  : _archivos = ArchivosDeLaBase(ruta),
        _fabrica = fabrica,
        _reloj = reloj,
        _esperar = esperar;

  final ArchivosDeLaBase _archivos;
  final DatabaseFactory _fabrica;
  final Reloj _reloj;
  final Future<void> Function(Duration) _esperar;

  static const int _miradas = 5;
  static const Duration _entreMiradas = Duration(milliseconds: 500);

  /// La arma entera al lado, y recién al final cambia los nombres.
  @override
  Future<void> reemplazarPor(
    ContenidoDeRespaldo contenido, {
    required AsientoBitacora asiento,
  }) async {
    if (!contenido.conAcceso) {
      throw ArgumentError('Sin los usuarios no entraría nadie.');
    }
    try {
      await _archivos.sinNadieMas(() => _reemplazar(contenido, asiento));
    } on RespaldoRechazado {
      rethrow;
    } on LaBaseEstaSana {
      rethrow;
    } on Object {
      throw const RestauracionSinTerminar();
    }
  }

  Future<void> _reemplazar(ContenidoDeRespaldo contenido, AsientoBitacora asiento) async {
    try {
      await _archivos.quitar(_archivos.lista);
      await _archivos.quitar(_archivos.armando);
      final Database nueva = await ArmadoDeLaBase.armar(
        _fabrica,
        _archivos.armando,
        contenido,
        deAfuera: false,
      );
      try {
        await _ponerAlDia(nueva, contenido);
        await BitacoraSqlite.insertarPropio(nueva, asiento);
      } finally {
        await nueva.close();
      }

      await _exigirQueNoEsteSana(salvoVacia: true);
      await _archivos.darPorLista();
      await _archivos.ponerLaLista(_reloj.momentoActual);
    } on Object {
      await _limpiar();
      rethrow;
    }
  }

  /// Lo que en la copia ya quedó viejo.
  static Future<void> _ponerAlDia(Database nueva, ContenidoDeRespaldo contenido) async {
    await nueva.update(
      'usuarios',
      <String, Object?>{'intentos_fallidos': 0, 'bloqueado_hasta': null},
    );
    if (contenido.equipo != null) {
      await SecuenciaDeDocumentosSqlite.dejarSalto(nueva, SecuenciaDeClientesSqlite.clave);
    }
  }

  /// Con [salvoVacia], una sin nada adentro se deja reemplazar.
  Future<void> _exigirQueNoEsteSana({bool salvoVacia = false}) async {
    final VistaDeLaBase? vista = await _mirar();
    if (vista is VistaSana && !(salvoVacia && vista.vacia && vista.version <= Esquema.version)) {
      throw const LaBaseEstaSana();
    }
  }

  /// Nulo si no se dejó mirar ninguna de las veces.
  Future<VistaDeLaBase?> _mirar() async {
    for (int i = 0; i < _miradas; i++) {
      if (i > 0) {
        await _esperar(_entreMiradas);
      }
      try {
        return await MiradaDeLaBase(_archivos, _fabrica).mirar();
      } on DatabaseException catch (error) {
        if (const <int>{5, 6}.contains((error.getResultCode() ?? 0) & 0xff)) {
          throw const BaseEnUso();
        }
      } on FileSystemException {
        // Un fallo acá no cambia el resultado.
      }
    }
    return null;
  }

  /// Si la dañada ya se apartó, la lista queda.
  Future<void> _limpiar() async {
    try {
      await _archivos.quitar(_archivos.armando);
      if (await _archivos.hayBase()) {
        await _archivos.quitar(_archivos.lista);
      }
    } on FileSystemException {
      // Un fallo acá no cambia el resultado.
    }
  }

  @override
  Future<void> apartar() async {
    try {
      await _archivos.sinNadieMas(() async {
        await _exigirQueNoEsteSana();
        await _archivos.quitar(_archivos.lista);
        await _archivos.apartar(_reloj.momentoActual);
      });
    } on FileSystemException {
      throw const RestauracionSinTerminar();
    } on BaseEnUso {
      throw const RestauracionSinTerminar();
    }
  }
}
