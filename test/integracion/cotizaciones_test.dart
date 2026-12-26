import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

/// Un tercer hijo de `Documento`, que no existe en produccion y no debe existir.
class _DocumentoDeOtroTipo extends Documento {
  _DocumentoDeOtroTipo()
      : super(
          id: 'x-1',
          numero: const NumeroDeDocumento(
            serie: SerieDeNumeracion.facturas,
            valor: 9999,
          ),
          fechaHora: DateTime.utc(2026, 9, 3, 15, 30),
          clienteId: null,
          usuarioId: 'u-1',
          dispositivoId: 'd-1',
          lineas: <LineaDocumento>[
            LineaProducto(
              id: 'l-x',
              orden: 1,
              descripcion: 'Lo que sea',
              cantidad: 1,
              precioUnitario: Colones.de(1000),
              descuento: const SinDescuento(),
            ),
          ],
          descuentoTotal: const SinDescuento(),
        );

  @override
  String get etiqueta => 'OTRO';

  @override
  String get tipoPersistido => 'OTRO';
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('el esquema versión 6', () {
    late Directory carpeta;

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
    });

    tearDown(() async => carpeta.delete(recursive: true));

    Future<Database> abrirEn(String ruta, int version) =>
        databaseFactoryFfi.openDatabase(
          ruta,
          options: OpenDatabaseOptions(
            version: version,
            onCreate: Esquema.crear,
            onUpgrade: Esquema.migrar,
          ),
        );

    test('las claves foráneas están apagadas, que es lo que deja borrar la tabla', () async {
      final Database db = await abrirEn('${carpeta.path}/pragma.db', Esquema.version);

      final List<Map<String, Object?>> filas = await db.rawQuery('PRAGMA foreign_keys');

      expect(
        filas.single.values.single,
        0,
        reason: 'La migración a la versión 6 borra `documentos`, que otras dos tablas '
            'referencian. Si alguien enciende las claves foráneas, esa migración deja de '
            'funcionar y hay que reescribirla con el procedimiento de doce pasos.',
      );

      await db.close();
    });

    test('una base en la versión 5 llega a la 6', () async {
      final String ruta = '${carpeta.path}/prueba.db';

      final Database vieja = await abrirEn(ruta, 5);
      await vieja.close();

      final Database nueva = await abrirEn(ruta, 6);

      expect(await nueva.getVersion(), 6);

      await nueva.close();
    });

    test('la reconstrucción conserva la factura, sus líneas y sus pagos', () async {
      final String ruta = '${carpeta.path}/con-datos.db';

      final Database vieja = await abrirEn(ruta, 5);
      await vieja.insert('documentos', <String, Object?>{
        'id': 'doc-1',
        'tipo': 'FACTURA',
        'serie': 'factura',
        'numero': 8000,
        'cliente_id': null,
        'usuario_id': 'u-1',
        'dispositivo_id': 'd-1',
        'fecha_hora': 1756700000000,
        'dia_contable': '2026-08-31',
        'estado': 'PAGADA',
        'subtotal': 63000,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': 63000,
      });
      await vieja.insert('lineas_documento', <String, Object?>{
        'id': 'l-1',
        'documento_id': 'doc-1',
        'orden': 1,
        'tipo': 'PRODUCTO',
        'descripcion': 'Tenis',
        'cantidad': 2,
        'precio_unitario': 30000,
        'tipo_descuento': 'NINGUNO',
        'valor_descuento': 0,
        'monto_descuento': 0,
        'subtotal': 60000,
      });
      await vieja.insert('pagos', <String, Object?>{
        'id': 'p-1',
        'documento_id': 'doc-1',
        'orden': 1,
        'forma': 'EFECTIVO',
        'monto': 63000,
        'efectivo_entregado': 70000,
        'referencia': null,
        'fecha_hora': 1756700000000,
      });
      await vieja.close();

      final Database nueva = await abrirEn(ruta, Esquema.version);

      final Map<String, Object?> documento = (await nueva.query('documentos')).single;
      expect(documento['id'], 'doc-1');
      expect(documento['numero'], 8000);
      expect(documento['dia_contable'], '2026-08-31');
      expect(documento['estado'], 'PAGADA');
      expect(documento['subtotal'], 63000);
      expect(documento['total'], 63000);
      expect(documento['fecha_hora'], 1756700000000);

      expect(documento['vence_el'], isNull);

      expect((await nueva.query('lineas_documento')).single['subtotal'], 60000);
      expect((await nueva.query('pagos')).single['efectivo_entregado'], 70000);

      await nueva.close();
    });

    test('el día contable acepta nulo después de la reconstrucción', () async {
      final Database db = await abrirEn('${carpeta.path}/nulo.db', Esquema.version);

      await db.insert('documentos', <String, Object?>{
        'id': 'cot-1',
        'tipo': 'COTIZACION',
        'serie': 'cotizacion',
        'numero': 8000,
        'cliente_id': null,
        'usuario_id': 'u-1',
        'dispositivo_id': 'd-1',
        'fecha_hora': 1756700000000,
        'dia_contable': null,
        'estado': 'VIGENTE',
        'subtotal': 10000,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': 10000,
        'vence_el': 1756900000000,
      });

      final Map<String, Object?> fila = (await db.query('documentos')).single;
      expect(fila['dia_contable'], isNull);
      expect(fila['vence_el'], 1756900000000);

      await db.close();
    });

    test('el índice del día contable sobrevive a la reconstrucción', () async {
      final Database db = await abrirEn('${carpeta.path}/indice.db', Esquema.version);

      final List<Map<String, Object?>> indices = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'documentos'",
      );

      expect(
        indices.map((Map<String, Object?> f) => f['name']),
        contains('idx_documentos_dia_contable'),
        reason: 'Borrar la tabla se lleva sus índices. Sin rehacerlo, el listado de la historia '
            'y el cierre de la historia recorren la tabla entera.',
      );

      await db.close();
    });

    test('la unicidad de serie y número sobrevive a la reconstrucción', () async {
      final Database db = await abrirEn('${carpeta.path}/unico.db', Esquema.version);

      Map<String, Object?> documento(String id) => <String, Object?>{
            'id': id,
            'tipo': 'FACTURA',
            'serie': 'factura',
            'numero': 8000,
            'usuario_id': 'u-1',
            'dispositivo_id': 'd-1',
            'fecha_hora': 1756700000000,
            'dia_contable': '2026-08-31',
            'estado': 'PAGADA',
            'subtotal': 1000,
            'tipo_desc_total': 'NINGUNO',
            'valor_desc_total': 0,
            'monto_desc_total': 0,
            'total': 1000,
          };

      await db.insert('documentos', documento('doc-1'));

      await expectLater(
        db.insert('documentos', documento('doc-2')),
        throwsA(isA<DatabaseException>()),
      );

      await db.close();
    });
  });

  group('guardar una cotización', () {
    late Directory carpeta;
    late Database db;
    late RepositorioDocumentosSqlite repositorio;
    late EjecutorDeTransacciones ejecutor;

    final DateTime emision = DateTime.utc(2026, 9, 3, 15, 30);

    Cotizacion cotizacion() => Cotizacion(
          id: 'c-1',
          numero: const NumeroDeDocumento(
            serie: SerieDeNumeracion.cotizaciones,
            valor: 8000,
          ),
          fechaHora: emision,
          clienteId: null,
          usuarioId: 'u-1',
          dispositivoId: 'd-1',
          lineas: <LineaDocumento>[
            LineaProducto(
              id: 'l-1',
              orden: 1,
              descripcion: 'Tenis',
              cantidad: 1,
              precioUnitario: Colones.de(30000),
              descuento: const SinDescuento(),
            ),
          ],
          descuentoTotal: const SinDescuento(),
          venceEl: Vencimiento.el(DateTime.utc(2026, 9, 6, 15, 30), desde: emision),
          estado: EstadoDeCotizacion.vigente,
        );

    Map<String, Object?> filaDeFactura(String id, int numero) => <String, Object?>{
          'id': id,
          'tipo': 'FACTURA',
          'serie': 'factura',
          'numero': numero,
          'usuario_id': 'u-1',
          'dispositivo_id': 'd-1',
          'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(emision),
          'dia_contable': '2026-09-03',
          'estado': 'PAGADA',
          'subtotal': 1000,
          'tipo_desc_total': 'NINGUNO',
          'valor_desc_total': 0,
          'monto_desc_total': 0,
          'total': 1000,
        };

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
      db = await databaseFactoryFfi.openDatabase(
        '${carpeta.path}/prueba.db',
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );
      repositorio = RepositorioDocumentosSqlite(db);
      ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
    });

    tearDown(() async {
      await db.close();
      await carpeta.delete(recursive: true);
    });

    Future<void> guardar() =>
        ejecutor.en((UnidadDeTrabajo uow) => repositorio.guardar(cotizacion(), uow));

    test('deja la fila con su tipo, su serie y su vencimiento', () async {
      await guardar();

      final Map<String, Object?> fila = (await db.query('documentos')).single;

      expect(fila['tipo'], 'COTIZACION');
      expect(fila['serie'], 'cotizacion');
      expect(fila['numero'], 8000);
      expect(fila['estado'], 'VIGENTE');
      expect(
        MarcaDeTiempo.aFechaObligatoria(fila['vence_el']!),
        DateTime.utc(2026, 9, 6, 15, 30),
      );
    });

    test('el día contable queda nulo, no en blanco ni en la fecha de hoy', () async {
      await guardar();

      expect((await db.query('documentos')).single['dia_contable'], isNull);
    });

    test('sus líneas se guardan igual que las de una factura', () async {
      await guardar();

      final Map<String, Object?> linea = (await db.query('lineas_documento')).single;
      expect(linea['descripcion'], 'Tenis');
      expect(linea['subtotal'], 30000);
    });

    test('no guarda ningún pago: una cotización no se cobra', () async {
      await guardar();

      expect(await db.query('pagos'), isEmpty);
    });

    test('la cotización 8000 convive con la factura 8000', () async {
      await guardar();

      await db.insert('documentos', filaDeFactura('f-1', 8000));

      expect(await db.query('documentos'), hasLength(2));
    });

    test('porId no devuelve una cotización, y tampoco se rompe con ella', () async {
      await guardar();

      expect(await repositorio.porId('c-1'), isNull);
    });

    test('un tercer hijo de Documento hace lanzar al adaptador, en vez de guardarse a medias',
        () async {
      await expectLater(
        ejecutor.en(
          (UnidadDeTrabajo uow) => repositorio.guardar(_DocumentoDeOtroTipo(), uow),
        ),
        throwsA(isA<ArgumentError>()),
      );

      expect(await db.query('documentos'), isEmpty);
    });

    test('porId sigue trayendo las facturas', () async {
      await db.insert('documentos', filaDeFactura('f-1', 8001));
      await db.insert('lineas_documento', <String, Object?>{
        'id': 'l-9',
        'documento_id': 'f-1',
        'orden': 1,
        'tipo': 'PRODUCTO',
        'descripcion': 'Tenis',
        'cantidad': 1,
        'precio_unitario': 1000,
        'tipo_descuento': 'NINGUNO',
        'valor_descuento': 0,
        'monto_descuento': 0,
        'subtotal': 1000,
      });

      expect((await repositorio.porId('f-1'))?.numero.valor, 8001);
    });
  });
}
