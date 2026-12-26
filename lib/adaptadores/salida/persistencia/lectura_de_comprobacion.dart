import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/dominio/credito/estado_de_cuenta.dart';
import '../../../nucleo/dominio/documento/cotizacion.dart';
import '../../../nucleo/dominio/documento/estado_de_cotizacion.dart';
import '../../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../../nucleo/dominio/sincronizacion/lector_de_mapa.dart';
import '../../../nucleo/dominio/sincronizacion/registro.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import '../../../nucleo/dominio/sincronizacion/validar_recibido.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'lectura_de_registros.dart';
import 'marca_de_tiempo.dart';
import 'tablas_del_esquema.dart';

/// Lee entera una base armada con un archivo de afuera, para no restaurar algo que después no abra
/// una pantalla o no deje sincronizar.
class LecturaDeComprobacion {
  const LecturaDeComprobacion(this._db);

  final Database _db;

  /// Lo que la lectura de registros vuelve a calcular en vez de leerlo, y las pantallas sí leen.
  static const Map<String, List<String>> _importes = <String, List<String>>{
    'documentos': <String>['subtotal', 'monto_desc_total', 'total'],
    'lineas_documento': <String>['monto_descuento', 'subtotal'],
    'cuentas_por_cobrar': <String>['monto_original', 'saldo', 'cobrado_de_mas'],
    'anulaciones': <String>['monto_por_devolver'],
  };

  static const int _porPausa = 50;

  /// Lanza [RespaldoDanado] si hay algo que no se puede leer.
  Future<void> exigir() async {
    try {
      await _exigirTipos();
      await _exigirImportes();
      await _exigirEstados();
      await _exigirRegistros();
    } on DatabaseException {
      rethrow;
    } on Object {
      throw const RespaldoDanado();
    }
  }

  /// SQLite guarda un texto en una columna de números sin quejarse.
  Future<void> _exigirTipos() async {
    for (final String tabla in (await TablasDelEsquema.de(_db)).keys) {
      final String malas = <String>[
        for (final Map<String, Object?> columna
            in await _db.rawQuery('PRAGMA table_info("$tabla")'))
          'typeof("${columna['name']}") NOT IN '
              "('null', '${(columna['type']! as String).toLowerCase()}')",
      ].join(' OR ');
      await _exigirNinguna('SELECT 1 FROM "$tabla" WHERE $malas LIMIT 1');
    }
  }

  Future<void> _exigirImportes() async {
    for (final MapEntry<String, List<String>> tabla in _importes.entries) {
      for (final String columna in tabla.value) {
        await _exigirNinguna(
          'SELECT 1 FROM ${tabla.key} WHERE $columna NOT BETWEEN 0 AND ? LIMIT 1',
          <Object?>[Colones.tope],
        );
      }
    }
  }

  Future<void> _exigirNinguna(String consulta, [List<Object?>? datos]) async {
    if ((await _db.rawQuery(consulta, datos)).isNotEmpty) {
      throw const RespaldoDanado();
    }
  }

  Future<void> _exigirEstados() async {
    for (final Map<String, Object?> fila
        in await _db.rawQuery('SELECT DISTINCT tipo, serie, estado FROM documentos')) {
      final SerieDeNumeracion serie;
      switch (fila['tipo']) {
        case Factura.claveDeTipo:
          serie = SerieDeNumeracion.facturas;
          EstadoDeFactura.desdeClave(fila['estado']! as String);
        case Cotizacion.claveDeTipo:
          serie = SerieDeNumeracion.cotizaciones;
          EstadoDeCotizacion.desdeClave(fila['estado']! as String);
        default:
          throw const RespaldoDanado();
      }
      if (fila['serie'] != serie.clave) {
        throw const RespaldoDanado();
      }
    }
    for (final Map<String, Object?> fila
        in await _db.rawQuery('SELECT DISTINCT estado FROM cuentas_por_cobrar')) {
      EstadoDeCuenta.desdeClave(fila['estado']! as String);
    }
  }

  Future<void> _exigirRegistros() async {
    const LectorDeRegistros lector = LectorDeRegistros(MarcaDeTiempo.aFechaObligatoria);
    final LecturaDeRegistros lectura = LecturaDeRegistros(_db);
    await _porPartes((await lectura.clientes()).values, (Registro r) => lector.leer(r.aMapa()));
    await _porPartes((await lectura.cotizaciones()).values, (Registro r) => lector.leer(r.aMapa()));
    await _porPartes((await lectura.ventas()).values, (Registro r) => lector.leer(r.aMapa()));

    final Iterable<String> asientos = (await _db.query('bitacora', columns: <String>['id']))
        .map((Map<String, Object?> fila) => fila['id']! as String);
    await _porPartes((await lectura.asientos(asientos)).values, (RegistroDeAsiento asiento) {
      if (RegistroDeAsiento.viaja(asiento.tipoDeAsiento)) {
        lector.leer(asiento.aMapa());
      } else {
        RegistroDeAsiento.desdeMapa(LectorDeMapa(asiento.aMapa()));
      }
    });
  }

  static Future<void> _porPartes<T>(Iterable<T> todos, void Function(T uno) mirar) async {
    int van = 0;
    for (final T uno in todos) {
      mirar(uno);
      if (++van % _porPausa == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
  }
}
