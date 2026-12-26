import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import '../../../nucleo/aplicacion/puertos/salida/reloj.dart';
import 'archivos_de_la_base.dart';
import 'esquema.dart';
import 'lector_de_la_base_sqlite.dart';
import 'mirada_de_la_base.dart';

/// Qué pasó al abrir la base.
sealed class ResultadoDeApertura {
  const ResultadoDeApertura();
}

final class BaseAbierta extends ResultadoDeApertura {
  const BaseAbierta(this.db);

  final Database db;
}

/// Está dañada, o no es de esta aplicación.
final class BaseDanada extends ResultadoDeApertura {
  const BaseDanada();
}

/// No hay base, y sí copias de una que hubo.
final class BaseQueFalta extends ResultadoDeApertura {
  const BaseQueFalta();
}

/// La hizo una versión más nueva de la aplicación.
final class BaseMasNueva extends ResultadoDeApertura {
  const BaseMasNueva();
}

/// Hay que actualizarla y no se pudo copiar antes, así que no se actualizó.
final class SinCopiaPrevia extends ResultadoDeApertura {
  const SinCopiaPrevia();
}

/// Falló por algo que no dice que esté dañada.
final class AperturaFallida extends ResultadoDeApertura {
  const AperturaFallida([this.codigo]);

  /// El de SQLite, si lo hubo.
  final int? codigo;
}

/// Abre la base del equipo, y nunca para escribir sin haberla mirado antes en solo lectura.
Future<ResultadoDeApertura> abrirLaBase({
  required String ruta,
  required DatabaseFactory fabrica,
  required AlmacenDeCopias copias,
  required Reloj reloj,
  bool comoInstalacionNueva = false,
}) async {
  try {
    return await _Apertura(ArchivosDeLaBase(ruta), fabrica, copias, reloj)
        .abrir(comoInstalacionNueva: comoInstalacionNueva);
  } on DatabaseException catch (error) {
    return AperturaFallida(error.getResultCode());
  } on Exception {
    return const AperturaFallida();
  }
}

class _Apertura {
  _Apertura(this._archivos, this._fabrica, this._copias, this._reloj)
      : _mirada = MiradaDeLaBase(_archivos, _fabrica);

  final ArchivosDeLaBase _archivos;
  final DatabaseFactory _fabrica;
  final AlmacenDeCopias _copias;
  final Reloj _reloj;
  final MiradaDeLaBase _mirada;

  Future<ResultadoDeApertura> abrir({required bool comoInstalacionNueva}) async {
    await _archivos.terminarLoPendiente(_reloj.momentoActual);
    switch (await _mirar()) {
      case VistaDanada():
        return const BaseDanada();
      case NoHayBase() || BaseSinTerminarDeCrear():
        if (!comoInstalacionNueva && (await _copias.listar()).isNotEmpty) {
          return const BaseQueFalta();
        }

        if (!await _archivos.hayBase()) {
          await _archivos.apartar(_reloj.momentoActual);
        }
      case VistaSana(:final int version) when version > Esquema.version:
        return const BaseMasNueva();
      case VistaSana(:final int version) when version < Esquema.version:
        if (!await _copiarAntes()) {
          return const SinCopiaPrevia();
        }
      case VistaSana():
        break;
    }
    return BaseAbierta(await _fabrica.openDatabase(_archivos.ruta, options: Esquema.opciones));
  }

  Future<VistaDeLaBase> _mirar() async {
    final VistaDeLaBase vista = await _mirada.mirar();
    switch (vista) {
      case BaseSinTerminarDeCrear():

        await _archivos.apartar(_reloj.momentoActual);
        return vista;
      case VistaSana(conDiario: true, :final int version) when version <= Esquema.version:
        return _mirada.terminarLoEscrito();
      case _:
        return vista;
    }
  }

  /// La copia de antes de actualizar.
  Future<bool> _copiarAntes() async {
    try {
      final Database db = await _mirada.enSoloLectura();
      try {
        await _copias.guardar(await LectorDeLaBaseSqlite.leer(
          db,
          momento: _reloj.momentoActual,
          conAcceso: true,
        ));
      } finally {
        await db.close();
      }
      return true;
    } on Object {
      return false;
    }
  }
}
