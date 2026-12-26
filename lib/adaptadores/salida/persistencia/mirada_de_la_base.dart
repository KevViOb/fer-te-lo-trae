import 'dart:io';

import 'package:sqflite_common/sqlite_api.dart';

import 'archivos_de_la_base.dart';
import 'armado_de_la_base.dart';
import 'tablas_del_esquema.dart';

/// Lo que se ve de la base sin escribirle nada.
sealed class VistaDeLaBase {
  const VistaDeLaBase();
}

final class NoHayBase extends VistaDeLaBase {
  const NoHayBase();
}

/// Un corte mientras se creaba.
final class BaseSinTerminarDeCrear extends VistaDeLaBase {
  const BaseSinTerminarDeCrear();
}

final class VistaDanada extends VistaDeLaBase {
  const VistaDanada();
}

final class VistaSana extends VistaDeLaBase {
  const VistaSana(this.version, {required this.vacia, this.conDiario = false});

  final int version;

  /// Si no tiene usuarios, ventas, cotizaciones ni clientes.
  final bool vacia;

  /// Si quedó algo a media escritura.
  final bool conDiario;
}

/// Otra ventana está escribiendo en la base.
final class BaseEnUso implements Exception {
  const BaseEnUso();
}

/// Mira si la base sirve, sin abrirla nunca para escribir.
class MiradaDeLaBase {
  const MiradaDeLaBase(this._archivos, this._fabrica);

  final ArchivosDeLaBase _archivos;
  final DatabaseFactory _fabrica;

  static const int _intentos = 3;

  /// Lanza [BaseEnUso], o lo que lance SQLite o el disco si no se dejó mirar.
  Future<VistaDeLaBase> mirar() async {
    for (int i = 0; i < _intentos; i++) {
      final String antes = await _archivos.senas();
      final VistaDeLaBase vista = await _unaVez();
      if (vista is! VistaDanada || await _archivos.senas() == antes) {
        return vista;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw const BaseEnUso();
  }

  /// La abre para escribir, que es cómo SQLite termina lo que quedó a medias, y la vuelve a mirar.
  Future<VistaDeLaBase> terminarLoEscrito() async => _ver(await _paraEscribir(_archivos.ruta));

  Future<VistaDeLaBase> _unaVez() async {
    if (!await _archivos.hayBase()) {
      return const NoHayBase();
    }
    if (await _archivos.quedoACrear()) {
      return await _archivos.tieneVersion() ? const VistaDanada() : const BaseSinTerminarDeCrear();
    }
    if (await File(_archivos.ruta).length() == 0) {
      return await _archivos.hayDiario() ? const VistaDanada() : const NoHayBase();
    }
    if (!await _archivos.pareceBase() && !await _archivos.hayDiario()) {
      return const VistaDanada();
    }
    try {
      final VistaDeLaBase vista = await _ver(await enSoloLectura());
      if (vista is! VistaDanada || !await _archivos.hayDiario()) {
        return vista;
      }
    } on DatabaseException catch (error) {
      if (!await _archivos.hayDiario()) {
        if (_diceDanada(error)) {
          return const VistaDanada();
        }
        rethrow;
      }
    }
    return _ensayar();
  }

  /// Hay un diario al lado.
  Future<VistaDeLaBase> _ensayar() async {
    await _archivos.copiarParaEnsayar();
    try {
      return switch (await _ver(await _paraEscribir(_archivos.ensayo))) {
        VistaSana(:final int version, :final bool vacia) =>
          VistaSana(version, vacia: vacia, conDiario: true),

        _ => const VistaDanada(),
      };
    } on DatabaseException catch (error) {
      if (_diceDanada(error)) {
        return const VistaDanada();
      }
      rethrow;
    } finally {
      await _archivos.quitar(_archivos.ensayo);
    }
  }

  static bool _diceDanada(DatabaseException error) =>
      const <int>{11, 26}.contains((error.getResultCode() ?? 0) & 0xff);

  Future<Database> enSoloLectura() => _fabrica.openDatabase(
        _archivos.ruta,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );

  /// Sin versión, para que no cree ni migre nada.
  Future<Database> _paraEscribir(String ruta) =>
      _fabrica.openDatabase(ruta, options: OpenDatabaseOptions(singleInstance: false));

  /// Una base vieja puede no tener todas.
  static Future<bool> _estaVacia(Database db, Set<String> tablas) async {
    for (final String tabla in const <String>['usuarios', 'documentos', 'clientes']) {
      if (tablas.contains(tabla) && (await db.query(tabla, limit: 1)).isNotEmpty) {
        return false;
      }
    }
    return true;
  }

  /// Mira [db] y la cierra.
  static Future<VistaDeLaBase> _ver(Database db) async {
    try {
      if (!await ArmadoDeLaBase.estaSana(db)) {
        return const VistaDanada();
      }
      final int version = await db.getVersion();
      final Set<String> tablas = (await TablasDelEsquema.de(db)).keys.toSet();
      if (version == 0 && tablas.isEmpty) {
        return const NoHayBase();
      }
      return version >= 1 && tablas.containsAll(const <String>{'usuarios', 'bitacora'})
          ? VistaSana(version, vacia: await _estaVacia(db, tablas))
          : const VistaDanada();
    } finally {
      await db.close();
    }
  }
}
