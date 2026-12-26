import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _emision = DateTime.utc(2026, 9, 3, 15, 30);

LineaProducto _linea(String id, int precio) => LineaProducto(
      id: id,
      orden: 1,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

Cotizacion _cotizacion({String id = 'c-1', int numero = 8000}) => Cotizacion(
      id: id,
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: numero),
      fechaHora: _emision,
      clienteId: null,
      usuarioId: 'u-1',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[_linea('lc-$id', 30000)],
      descuentoTotal: const SinDescuento(),
      venceEl: Vencimiento.el(DateTime.utc(2026, 9, 6, 15, 30), desde: _emision),
      estado: EstadoDeCotizacion.vigente,
    );

Factura _factura({
  String id = 'f-1',
  int numero = 8000,
  String? cotizacionOrigenId,
}) =>
    Factura(
      id: id,
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero),
      fechaHora: _emision,
      diaContable: DiaContable.deEmision(_emision),
      clienteId: null,
      usuarioId: 'u-1',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[_linea('lf-$id', 30000)],
      descuentoTotal: const SinDescuento(),
      estado: EstadoDeFactura.pagada,
      pagos: <Pago>[
        PagoEfectivo(
          id: 'p-$id',
          monto: Colones.de(30000),
          fechaHora: _emision,
          efectivoEntregado: Colones.de(30000),
        ),
      ],
      cotizacionOrigenId: cotizacionOrigenId,
    );

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory carpeta;

  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
  });

  tearDown(() async => carpeta.delete(recursive: true));

  Future<Database> abrirEn(String ruta, int version) => databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

  group('el esquema versión 7', () {
    test('una base en la versión 6 llega a la 7', () async {
      final String ruta = '${carpeta.path}/prueba.db';

      final Database vieja = await abrirEn(ruta, 6);
      await vieja.close();

      final Database nueva = await abrirEn(ruta, 7);

      expect(await nueva.getVersion(), 7);

      await nueva.close();
    });

    test('crear en la versión 6 no trae la columna de la 7', () async {
      final Database db = await abrirEn('${carpeta.path}/seis.db', 6);

      final Set<String> columnas = (await db.rawQuery('PRAGMA table_info(documentos)'))
          .map((Map<String, Object?> f) => f['name']! as String)
          .toSet();

      expect(columnas, isNot(contains('cotizacion_origen_id')));

      await db.close();
    });

    test('y en la versión 7 sí, nulable', () async {
      final Database db = await abrirEn('${carpeta.path}/siete.db', Esquema.version);

      final Map<String, Object?> columna =
          (await db.rawQuery('PRAGMA table_info(documentos)')).firstWhere(
        (Map<String, Object?> f) => f['name'] == 'cotizacion_origen_id',
      );

      expect(columna['notnull'], 0, reason: 'la mayoría de las ventas no vienen de una cotización');

      await db.close();
    });

    test('la factura que ya existía sobrevive, con la columna nueva en nulo', () async {
      final String ruta = '${carpeta.path}/con-datos.db';

      final Database vieja = await abrirEn(ruta, 6);
      await vieja.insert('documentos', <String, Object?>{
        'id': 'doc-1',
        'tipo': 'FACTURA',
        'serie': 'factura',
        'numero': 8000,
        'usuario_id': 'u-1',
        'dispositivo_id': 'd-1',
        'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(_emision),
        'dia_contable': '2026-09-03',
        'estado': 'PAGADA',
        'subtotal': 1000,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': 1000,
      });
      await vieja.close();

      final Database nueva = await abrirEn(ruta, Esquema.version);
      final Map<String, Object?> fila = (await nueva.query('documentos')).single;

      expect(fila['id'], 'doc-1');
      expect(fila['numero'], 8000);

      expect(fila.containsKey('cotizacion_origen_id'), isTrue);
      expect(fila['cotizacion_origen_id'], isNull);

      await nueva.close();
    });

    test('en la 7 dos facturas no pueden apuntar a la misma cotización, y en la 17 sí', () async {
      final Database vieja = await abrirEn('${carpeta.path}/siete.db', 7);
      Future<void> facturaCruda(int numero) => vieja.insert('documentos', <String, Object?>{
            'id': 'f-$numero',
            'tipo': 'FACTURA',
            'serie': 'factura',
            'numero': numero,
            'usuario_id': 'u-1',
            'dispositivo_id': 'd-1',
            'fecha_hora': 0,
            'estado': 'PAGADA',
            'subtotal': 0,
            'tipo_desc_total': 'NINGUNO',
            'valor_desc_total': 0,
            'monto_desc_total': 0,
            'total': 0,
            'cotizacion_origen_id': 'c-1',
          });
      await facturaCruda(8000);
      await expectLater(
        facturaCruda(8001),
        throwsA(isA<DatabaseException>()
            .having((DatabaseException e) => e.isUniqueConstraintError(), 'es el índice', isTrue)),
      );
      await vieja.close();

      final Database db = await abrirEn('${carpeta.path}/varias.db', Esquema.version);
      final RepositorioDocumentosSqlite repositorio = RepositorioDocumentosSqlite(db);
      final EjecutorDeTransacciones ejecutor =
          EjecutorDeTransacciones(MotorTransaccionalSqlite(db));

      await ejecutor.en((UnidadDeTrabajo uow) => repositorio.guardar(_cotizacion(), uow));
      await ejecutor.en(
        (UnidadDeTrabajo uow) =>
            repositorio.guardar(_factura(cotizacionOrigenId: 'c-1'), uow),
      );

      await ejecutor.en(
        (UnidadDeTrabajo uow) => repositorio.guardar(
          _factura(id: 'f-2', numero: 8001, cotizacionOrigenId: 'c-1'),
          uow,
        ),
      );

      expect(await db.query('documentos', where: "tipo = 'FACTURA'"), hasLength(2));

      await db.close();
    });

    test('muchas facturas sin cotización de origen conviven sin problema', () async {
      final Database db = await abrirEn('${carpeta.path}/nulos.db', Esquema.version);
      final RepositorioDocumentosSqlite repositorio = RepositorioDocumentosSqlite(db);
      final EjecutorDeTransacciones ejecutor =
          EjecutorDeTransacciones(MotorTransaccionalSqlite(db));

      for (int i = 0; i < 3; i++) {
        await ejecutor.en(
          (UnidadDeTrabajo uow) =>
              repositorio.guardar(_factura(id: 'f-$i', numero: 8000 + i), uow),
        );
      }

      expect(await db.query('documentos'), hasLength(3));

      await db.close();
    });
  });

  group('las dos puertas nuevas del repositorio', () {
    late Database db;
    late RepositorioDocumentosSqlite repositorio;
    late EjecutorDeTransacciones ejecutor;

    setUp(() async {
      db = await abrirEn('${carpeta.path}/puertas.db', Esquema.version);
      repositorio = RepositorioDocumentosSqlite(db);
      ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
      await ejecutor.en((UnidadDeTrabajo uow) => repositorio.guardar(_cotizacion(), uow));
    });

    tearDown(() async => db.close());

    test('sin conversión, nadie reclama la cotización', () async {
      expect(await repositorio.facturasDeCotizacion('c-1'), isEmpty);
    });

    test('con conversión, devuelve la factura que la generó, con su número', () async {
      await ejecutor.en(
        (UnidadDeTrabajo uow) =>
            repositorio.guardar(_factura(cotizacionOrigenId: 'c-1'), uow),
      );

      final Factura factura = (await repositorio.facturasDeCotizacion('c-1')).single;

      expect(factura.numero.presentado, 'F-8000');
      expect(factura.cotizacionOrigenId, 'c-1');
    });

    test('una cotización que no existe no confunde a nadie', () async {
      expect(await repositorio.facturasDeCotizacion('no-existe'), isEmpty);
    });

    test('convertida en los dos equipos, las devuelve todas y siempre en el mismo orden',
        () async {
      for (final (String id, int numero, Duration cuando) in <(String, int, Duration)>[
        ('f-a', 8001, const Duration(hours: 1)),
        ('f-b', 8000, const Duration(hours: 1)),
        ('f-c', 12, Duration.zero),
      ]) {
        await ejecutor.en((UnidadDeTrabajo uow) => repositorio.guardar(
              _factura(id: id, numero: numero, cotizacionOrigenId: 'c-1'),
              uow,
            ));
        await db.update(
          'documentos',
          <String, Object?>{
            'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(_emision.add(cuando)),
          },
          where: 'id = ?',
          whereArgs: <Object?>[id],
        );
      }

      final List<Factura> facturas = await repositorio.facturasDeCotizacion('c-1');

      expect(
        facturas.map((Factura f) => f.numero.presentado),
        <String>['F-0012', 'F-8000', 'F-8001'],
      );
      for (final Factura f in facturas) {
        expect(f.lineas.single.id, 'lf-${f.id}', reason: 'Cada una con lo suyo');
        expect(f.pagos.single.id, 'p-${f.id}', reason: 'Cada una con lo suyo');
      }
    });

    test('marcar dos veces lanza con el número de la cotización', () async {
      await ejecutor.en((UnidadDeTrabajo uow) => repositorio.marcarConvertida('c-1', uow));

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) => repositorio.marcarConvertida('c-1', uow)),
        throwsA(isA<CotizacionYaConvertida>()
            .having((CotizacionYaConvertida e) => e.motivo, 'motivo', contains('C-8000'))),
      );
    });

    test('marcar algo que no es una cotización lanza y no lo toca', () async {
      await ejecutor.en((UnidadDeTrabajo uow) => repositorio.guardar(_factura(), uow));

      for (final String id in <String>['no-existe', 'f-1']) {
        await expectLater(
          ejecutor.en((UnidadDeTrabajo uow) => repositorio.marcarConvertida(id, uow)),
          throwsArgumentError,
          reason: id,
        );
      }
      expect((await repositorio.porId('f-1'))!.estado, EstadoDeFactura.pagada);
    });

    test('marcarConvertida cambia el estado de la fila y nada más', () async {
      await ejecutor.en((UnidadDeTrabajo uow) => repositorio.marcarConvertida('c-1', uow));

      final Cotizacion? cotizacion = await repositorio.cotizacionPorId('c-1');

      expect(cotizacion, isNotNull);
      expect(cotizacion!.fueConvertida, isTrue);
      expect(cotizacion.numero.presentado, 'C-8000');
      expect(cotizacion.total, Colones.de(30000));
      expect(cotizacion.venceEl.cuando, DateTime.utc(2026, 9, 6, 15, 30));
    });

    test('una cotización ya vencida también se puede marcar y volver a leer', () async {
      final Cotizacion vieja = Cotizacion(
        id: 'c-2',
        numero: const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 8001),
        fechaHora: DateTime.utc(2026, 7, 1),
        clienteId: null,
        usuarioId: 'u-1',
        dispositivoId: 'd-1',
        lineas: <LineaDocumento>[_linea('lc-2', 5000)],
        descuentoTotal: const SinDescuento(),
        venceEl: Vencimiento.leido(DateTime.utc(2026, 7, 4)),
        estado: EstadoDeCotizacion.vigente,
      );
      await ejecutor.en((UnidadDeTrabajo uow) => repositorio.guardar(vieja, uow));

      await ejecutor.en((UnidadDeTrabajo uow) => repositorio.marcarConvertida('c-2', uow));

      final Cotizacion leida = (await repositorio.cotizacionPorId('c-2'))!;
      expect(leida.fueConvertida, isTrue);
      expect(leida.estaVencidaA(DateTime.utc(2026, 9, 3)), isTrue);
    });

    test('si algo falla después de marcar, no queda ni la marca ni la factura', () async {
      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) async {
          await repositorio.marcarConvertida('c-1', uow);
          await repositorio.guardar(_factura(cotizacionOrigenId: 'c-1'), uow);
          throw StateError('el PDF explotó, digamos');
        }),
        throwsA(isA<StateError>()),
      );

      expect((await repositorio.cotizacionPorId('c-1'))!.fueConvertida, isFalse);
      expect(await repositorio.facturasDeCotizacion('c-1'), isEmpty);
    });
  });
}
