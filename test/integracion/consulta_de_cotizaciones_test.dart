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
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

Future<Database> _abrir() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

DiaContable _dia(String texto) => DiaContable.deTexto(texto);

/// Inserta una fila directamente, sin pasar por el dominio.
Future<void> _insertarCotizacion(
  Database db, {
  required String id,
  required int numero,
  required DateTime entregadaEl,
  String? clienteId,
  int total = 30000,
  DateTime? venceEl,
}) =>
    db.insert('documentos', <String, Object?>{
      'id': id,
      'tipo': Cotizacion.claveDeTipo,
      'serie': SerieDeNumeracion.cotizaciones.clave,
      'numero': numero,
      'cliente_id': clienteId,
      'usuario_id': 'u-1',
      'dispositivo_id': 'd-1',
      'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(entregadaEl),
      'dia_contable': null,
      'estado': 'VIGENTE',
      'vence_el': MarcaDeTiempo.aEnteroObligatorio(
        venceEl ?? entregadaEl.add(const Duration(days: 3)),
      ),
      'subtotal': total,
      'tipo_desc_total': 'NINGUNO',
      'valor_desc_total': 0,
      'monto_desc_total': 0,
      'total': total,
    });

/// Una factura del mismo día, para comprobar que el listado no la trae.
Future<void> _insertarFactura(
  Database db, {
  required String id,
  required int numero,
  required String diaContable,
  required DateTime emitidaEl,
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
      'estado': 'PAGADA',
      'subtotal': 1000,
      'tipo_desc_total': 'NINGUNO',
      'valor_desc_total': 0,
      'monto_desc_total': 0,
      'total': 1000,
    });

List<int> _numeros(List<ResumenDeCotizacion> filas) =>
    filas.map((ResumenDeCotizacion f) => f.numero.valor).toList();

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late RepositorioDocumentos repositorio;

  setUp(() async {
    db = await _abrir();
    repositorio = RepositorioDocumentosSqlite(db);
  });

  tearDown(() => db.close());

  group('el filtro por día', () {
    setUp(() async {
      await _insertarCotizacion(db, id: 'a', numero: 1, entregadaEl: DateTime(2026, 8, 12, 10));
      await _insertarCotizacion(db, id: 'b', numero: 2, entregadaEl: DateTime(2026, 8, 13, 10));
      await _insertarCotizacion(db, id: 'c', numero: 3, entregadaEl: DateTime(2026, 8, 14, 10));
    });

    test('solo se listan las del día elegido', () async {
      final List<ResumenDeCotizacion> filas =
          await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')));

      expect(_numeros(filas), <int>[2]);
    });

    test('los dos vecinos quedan afuera', () async {
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-12')))),
          <int>[1]);
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-14')))),
          <int>[3]);
    });
  });

  group('el día es de calendario, sin el corte de las 22:00', () {
    setUp(() async {
      await _insertarCotizacion(
        db,
        id: 'tarde',
        numero: 9,
        entregadaEl: DateTime(2026, 8, 13, 22, 30),
      );
    });

    test('una cotización de las 22:30 es del mismo día', () async {
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))),
          <int>[9]);
    });

    test('y no del día siguiente', () async {
      expect(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-14'))), isEmpty);
    });
  });

  group('los bordes del rango', () {
    setUp(() async {
      await _insertarCotizacion(
        db,
        id: 'medianoche',
        numero: 1,
        entregadaEl: DateTime(2026, 8, 13),
      );
      await _insertarCotizacion(
        db,
        id: 'ultimo',
        numero: 2,
        entregadaEl: DateTime(2026, 8, 13, 23, 59, 59, 999),
      );
      await _insertarCotizacion(
        db,
        id: 'siguiente',
        numero: 3,
        entregadaEl: DateTime(2026, 8, 14),
      );
    });

    test('la medianoche y el último milisegundo entran; el día siguiente no', () async {
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))),
          <int>[2, 1]);
    });
  });

  group('el filtro por semana, mes y año', () {
    setUp(() async {
      await _insertarCotizacion(db, id: 'a', numero: 1, entregadaEl: DateTime(2026, 8, 10, 9));
      await _insertarCotizacion(db, id: 'b', numero: 2, entregadaEl: DateTime(2026, 8, 16, 9));
      await _insertarCotizacion(db, id: 'c', numero: 3, entregadaEl: DateTime(2026, 8, 25, 9));
      await _insertarCotizacion(db, id: 'd', numero: 4, entregadaEl: DateTime(2026, 9, 2, 9));
      await _insertarCotizacion(db, id: 'e', numero: 5, entregadaEl: DateTime(2025, 8, 13, 9));
    });

    test('la semana va de lunes a domingo', () async {
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.semana(_dia('2026-08-13')))),
          <int>[2, 1]);
    });

    test('el mes trae los tres de agosto de 2026', () async {
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.mes(_dia('2026-08-13')))),
          <int>[3, 2, 1]);
    });

    test('el año deja afuera el de 2025', () async {
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.anio(_dia('2026-08-13')))),
          <int>[4, 3, 2, 1]);
    });
  });

  group('solo cotizaciones', () {
    setUp(() async {
      await _insertarCotizacion(db, id: 'c1', numero: 1, entregadaEl: DateTime(2026, 8, 13, 10));
      await _insertarFactura(
        db,
        id: 'f1',
        numero: 1,
        diaContable: '2026-08-13',
        emitidaEl: DateTime(2026, 8, 13, 11),
      );
    });

    test('la factura del mismo día no aparece', () async {
      expect(_numeros(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))),
          <int>[1]);
    });

    test('y el listado de facturas sigue sin traer la cotización', () async {
      final List<Object> facturas =
          await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')));

      expect(facturas, hasLength(1));
    });
  });

  group('lo que trae cada fila', () {
    test('el número con su prefijo, el total y el vencimiento', () async {
      await _insertarCotizacion(
        db,
        id: 'c1',
        numero: 8000,
        entregadaEl: DateTime(2026, 8, 13, 10),
        total: 54000,
        venceEl: DateTime(2026, 8, 16, 10),
      );

      final ResumenDeCotizacion fila =
          (await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))).single;

      expect(fila.id, 'c1');
      expect(fila.numero.presentado, 'C-8000');
      expect(fila.total, Colones.de(54000));
      expect(fila.venceEl.cuando, DateTime(2026, 8, 16, 10).toUtc());
    });

    test('el nombre del cliente, no su identificador', () async {
      await db.insert('clientes', <String, Object?>{
        'id': 'cli-1',
        'codigo': 8000,
        'nombre': 'Ana Pérez',
        'creado_en': MarcaDeTiempo.aEnteroObligatorio(DateTime(2026, 8, 1)),
      });
      await _insertarCotizacion(
        db,
        id: 'c1',
        numero: 1,
        entregadaEl: DateTime(2026, 8, 13, 10),
        clienteId: 'cli-1',
      );

      final ResumenDeCotizacion fila =
          (await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))).single;

      expect(fila.cliente, 'Ana Pérez');
    });

    test('sin cliente, la fila lo dice con nulo y no con un texto inventado', () async {
      await _insertarCotizacion(db, id: 'c1', numero: 1, entregadaEl: DateTime(2026, 8, 13, 10));

      final ResumenDeCotizacion fila =
          (await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))).single;

      expect(fila.cliente, isNull);
    });

    test('la fila sabe decir si está vencida, contra el instante que se le pase', () async {
      await _insertarCotizacion(
        db,
        id: 'c1',
        numero: 1,
        entregadaEl: DateTime(2026, 8, 13, 10),
        venceEl: DateTime(2026, 8, 16, 10),
      );

      final ResumenDeCotizacion fila =
          (await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))).single;

      expect(fila.estaVencidaA(DateTime(2026, 8, 16, 10)), isFalse);
      expect(fila.estaVencidaA(DateTime(2026, 8, 16, 10, 0, 0, 1)), isTrue);
    });
  });

  group('el orden y el período vacío', () {
    test('de la más reciente a la más vieja', () async {
      await _insertarCotizacion(db, id: 'a', numero: 1, entregadaEl: DateTime(2026, 8, 13, 9));
      await _insertarCotizacion(db, id: 'b', numero: 2, entregadaEl: DateTime(2026, 8, 13, 17));

      expect(_numeros(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13')))),
          <int>[2, 1]);
    });

    test('un período sin cotizaciones devuelve la lista vacía, no un error', () async {
      expect(await repositorio.cotizacionesDe(Periodo.dia(_dia('2026-08-13'))), isEmpty);
    });
  });

  group('el detalle', () {
    test('una cotización que no existe devuelve null', () async {
      expect(await repositorio.cotizacionPorId('no-existe'), isNull);
    });

    test('una cotización guardada vuelve entera', () async {
      await _insertarCotizacion(
        db,
        id: 'c1',
        numero: 8000,
        entregadaEl: DateTime(2026, 8, 13, 10),
        venceEl: DateTime(2026, 8, 16, 10),
        total: 30000,
      );
      await db.insert('lineas_documento', <String, Object?>{
        'id': 'l-1',
        'documento_id': 'c1',
        'orden': 1,
        'tipo': 'PRODUCTO',
        'descripcion': 'Tenis',
        'talla': '42',
        'cantidad': 1,
        'precio_unitario': 30000,
        'tipo_descuento': 'NINGUNO',
        'valor_descuento': 0,
        'monto_descuento': 0,
        'subtotal': 30000,
      });

      final Cotizacion leida = (await repositorio.cotizacionPorId('c1'))!;

      expect(leida.numero.presentado, 'C-8000');
      expect(leida.estado, EstadoDeCotizacion.vigente);
      expect(leida.lineas, hasLength(1));
      expect(leida.lineas.single.lineaImpresa(), contains('Tenis'));
      expect(leida.total, Colones.de(30000));

      expect(leida.venceEl.cuando, DateTime(2026, 8, 16, 10).toUtc());
      expect(leida.estaVencidaA(DateTime(2026, 8, 17)), isTrue);
    });

    test('el identificador de una factura no devuelve nada por esta puerta', () async {
      await _insertarFactura(
        db,
        id: 'f1',
        numero: 1,
        diaContable: '2026-08-13',
        emitidaEl: DateTime(2026, 8, 13, 11),
      );

      expect(await repositorio.cotizacionPorId('f1'), isNull);
    });
  });
}
