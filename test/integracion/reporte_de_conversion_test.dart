import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

Future<Database> _abrir() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

DiaContable _dia(String texto) => DiaContable.deTexto(texto);

/// Inserta una cotización directamente, sin pasar por el dominio.
Future<void> _insertarCotizacion(
  Database db, {
  required String id,
  required int numero,
  required DateTime entregadaEl,
  bool convertida = false,
  int total = 30000,
}) =>
    db.insert('documentos', <String, Object?>{
      'id': id,
      'tipo': Cotizacion.claveDeTipo,
      'serie': SerieDeNumeracion.cotizaciones.clave,
      'numero': numero,
      'usuario_id': 'u-1',
      'dispositivo_id': 'd-1',
      'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(entregadaEl),
      'dia_contable': null,
      'estado': convertida
          ? EstadoDeCotizacion.convertida.clave
          : EstadoDeCotizacion.vigente.clave,
      'vence_el':
          MarcaDeTiempo.aEnteroObligatorio(entregadaEl.add(const Duration(days: 3))),
      'subtotal': total,
      'tipo_desc_total': 'NINGUNO',
      'valor_desc_total': 0,
      'monto_desc_total': 0,
      'total': total,
    });

/// Una factura, para comprobar que el reporte no la cuenta ni como entregada ni como convertida.
Future<void> _insertarFactura(
  Database db, {
  required String id,
  required int numero,
  required String diaContable,
  required DateTime emitidaEl,
  String? cotizacionOrigenId,
}) =>
    db.insert('documentos', <String, Object?>{
      'id': id,
      'tipo': 'FACTURA',
      'serie': SerieDeNumeracion.facturas.clave,
      'numero': numero,
      'usuario_id': 'u-1',
      'dispositivo_id': 'd-1',
      'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(emitidaEl),
      'dia_contable': diaContable,
      'estado': 'EMITIDA',
      'vence_el': null,
      'cotizacion_origen_id': cotizacionOrigenId,
      'subtotal': 30000,
      'tipo_desc_total': 'NINGUNO',
      'valor_desc_total': 0,
      'monto_desc_total': 0,
      'total': 30000,
    });

void main() {
  sqfliteFfiInit();

  late Database db;
  late RepositorioDocumentos repositorio;

  setUp(() async {
    db = await _abrir();
    repositorio = RepositorioDocumentosSqlite(db);
  });

  tearDown(() => db.close());

  group('el denominador es la cohorte', () {
    test('una convertida el mes siguiente cuenta en el mes en que se entregó', () async {
      await _insertarCotizacion(db,
          id: 'c-1',
          numero: 1,
          entregadaEl: DateTime(2026, 9, 15, 10),
          convertida: true);
      await _insertarFactura(db,
          id: 'f-1',
          numero: 1,
          diaContable: '2026-10-03',
          emitidaEl: DateTime(2026, 10, 3, 9),
          cotizacionOrigenId: 'c-1');

      final TasaDeConversion septiembre =
          await repositorio.conversionDe(Periodo.mes(_dia('2026-09-15')));
      final TasaDeConversion octubre =
          await repositorio.conversionDe(Periodo.mes(_dia('2026-10-03')));

      expect(septiembre.entregadas, 1);
      expect(septiembre.convertidas, 1);
      expect(septiembre.porcentaje, 100);

      expect(octubre.entregadas, 0);
      expect(octubre.convertidas, 0);
      expect(octubre.porcentaje, 0);
    });

    test('cuenta las de su período y ninguna de otro', () async {
      await _insertarCotizacion(db,
          id: 'c-1', numero: 1, entregadaEl: DateTime(2026, 9, 2, 8), convertida: true);
      await _insertarCotizacion(db,
          id: 'c-2', numero: 2, entregadaEl: DateTime(2026, 9, 20, 16));
      await _insertarCotizacion(db,
          id: 'c-3', numero: 3, entregadaEl: DateTime(2026, 10, 1, 9), convertida: true);

      final TasaDeConversion septiembre =
          await repositorio.conversionDe(Periodo.mes(_dia('2026-09-10')));

      expect(septiembre.entregadas, 2);
      expect(septiembre.convertidas, 1);
      expect(septiembre.porcentaje, 50);
    });
  });

  group('cuenta cotizaciones, no facturas', () {
    test('una factura del mismo día no entra a ninguno de los dos números', () async {
      await _insertarCotizacion(db,
          id: 'c-1', numero: 1, entregadaEl: DateTime(2026, 9, 15, 10));
      await _insertarFactura(db,
          id: 'f-1',
          numero: 1,
          diaContable: '2026-09-15',
          emitidaEl: DateTime(2026, 9, 15, 11));

      final TasaDeConversion tasa =
          await repositorio.conversionDe(Periodo.dia(_dia('2026-09-15')));

      expect(tasa.entregadas, 1, reason: 'La factura no es una cotización entregada');
      expect(tasa.convertidas, 0);
    });

    test('la factura que salió de la conversión tampoco se cuenta dos veces', () async {
      await _insertarCotizacion(db,
          id: 'c-1',
          numero: 1,
          entregadaEl: DateTime(2026, 9, 15, 10),
          convertida: true);
      await _insertarFactura(db,
          id: 'f-1',
          numero: 1,
          diaContable: '2026-09-15',
          emitidaEl: DateTime(2026, 9, 15, 11),
          cotizacionOrigenId: 'c-1');

      final TasaDeConversion tasa =
          await repositorio.conversionDe(Periodo.dia(_dia('2026-09-15')));

      expect(tasa.entregadas, 1);
      expect(tasa.convertidas, 1);
      expect(tasa.porcentaje, 100);
    });
  });

  group('los bordes del rango', () {
    test('el último milisegundo del día entra, y la medianoche siguiente no', () async {
      await _insertarCotizacion(db,
          id: 'c-tarde',
          numero: 1,
          entregadaEl: DateTime(2026, 9, 15, 23, 59, 59, 999));
      await _insertarCotizacion(db,
          id: 'c-manana', numero: 2, entregadaEl: DateTime(2026, 9, 16));

      final TasaDeConversion quince =
          await repositorio.conversionDe(Periodo.dia(_dia('2026-09-15')));

      expect(quince.entregadas, 1);
    });

    test('una entregada a las 22:30 es de ese día y no del siguiente', () async {
      await _insertarCotizacion(db,
          id: 'c-1', numero: 1, entregadaEl: DateTime(2026, 9, 15, 22, 30));

      expect((await repositorio.conversionDe(Periodo.dia(_dia('2026-09-15')))).entregadas, 1);
      expect((await repositorio.conversionDe(Periodo.dia(_dia('2026-09-16')))).entregadas, 0);
    });
  });

  group('sin cotizaciones en el período', () {
    test('devuelve cero y cero, no null', () async {
      final TasaDeConversion tasa =
          await repositorio.conversionDe(Periodo.mes(_dia('2026-09-15')));

      expect(tasa.entregadas, 0);
      expect(tasa.convertidas, 0);
      expect(tasa.porcentaje, 0);
    });

    test('con cotizaciones y ninguna convertida, el denominador no es cero', () async {
      await _insertarCotizacion(db,
          id: 'c-1', numero: 1, entregadaEl: DateTime(2026, 9, 15, 10));
      await _insertarCotizacion(db,
          id: 'c-2', numero: 2, entregadaEl: DateTime(2026, 9, 16, 10));

      final TasaDeConversion tasa =
          await repositorio.conversionDe(Periodo.mes(_dia('2026-09-15')));

      expect(tasa.entregadas, 2);
      expect(tasa.convertidas, 0);
      expect(tasa.porcentaje, 0);
    });
  });
}
