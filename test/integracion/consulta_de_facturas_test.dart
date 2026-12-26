import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/pdf/generador_pdf_impreso.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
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

/// Inserta una fila de `documentos` directamente, sin pasar por el dominio.
Future<void> _insertar(
  Database db, {
  required String id,
  required int numero,
  required String diaContable,
  String tipo = 'FACTURA',
  SerieDeNumeracion serie = SerieDeNumeracion.facturas,
  String estado = 'PAGADA',
  String? clienteId,
  int total = 30000,
  DateTime? fechaHora,
}) =>
    db.insert('documentos', <String, Object?>{
      'id': id,
      'tipo': tipo,
      'serie': serie.clave,
      'numero': numero,
      'cliente_id': clienteId,
      'usuario_id': 'u-1',
      'dispositivo_id': 'd-1',
      'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(
          fechaHora ?? DateTime.utc(2026, 8, 13, 15, 0)),
      'dia_contable': diaContable,
      'estado': estado,
      'subtotal': total,
      'tipo_desc_total': 'SIN',
      'valor_desc_total': 0,
      'monto_desc_total': 0,
      'total': total,
    });

/// Inserta un cliente, para que el `LEFT JOIN` del listado tenga a quién nombrar.
Future<void> _insertarCliente(Database db,
        {required String id, required int codigo, required String nombre}) =>
    db.insert('clientes', <String, Object?>{
      'id': id,
      'codigo': codigo,
      'nombre': nombre,
      'whatsapp': null,
      'correo': null,
      'creado_en': MarcaDeTiempo.aEnteroObligatorio(DateTime.utc(2026, 1, 1)),
    });

List<int> _numeros(List<ResumenDeFactura> filas) =>
    filas.map((ResumenDeFactura r) => r.numero.valor).toList();

/// Una base que cuenta las consultas y guarda con qué se la llamó.
class _BaseQueCuenta implements Database {
  _BaseQueCuenta(this._real);

  final Database _real;

  int consultas = 0;
  String? tabla;
  String? crudo;
  String? donde;
  List<Object?>? argumentos;
  String? orden;

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    consultas++;
    tabla = table;
    donde = where;
    argumentos = whereArgs;
    orden = orderBy;

    return _real.query(
      table,
      distinct: distinct,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      groupBy: groupBy,
      having: having,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) {
    consultas++;
    crudo = sql;
    argumentos = arguments;
    return _real.rawQuery(sql, arguments);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
      await _insertar(db, id: 'a', numero: 1, diaContable: '2026-08-12');
      await _insertar(db, id: 'b', numero: 2, diaContable: '2026-08-13');
      await _insertar(db, id: 'c', numero: 3, diaContable: '2026-08-14');
    });

    test('solo se listan las facturas de ese día', () async {
      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')));

      expect(_numeros(filas), <int>[2]);
    });

    test('los dos vecinos quedan afuera', () async {
      expect(_numeros(await repositorio.facturasDe(Periodo.dia(_dia('2026-08-12')))),
          <int>[1]);
      expect(_numeros(await repositorio.facturasDe(Periodo.dia(_dia('2026-08-14')))),
          <int>[3]);
    });
  });

  group('el filtro por semana', () {
    setUp(() async {
      await _insertar(db, id: 'a', numero: 1, diaContable: '2026-08-09');
      await _insertar(db, id: 'b', numero: 2, diaContable: '2026-08-10');
      await _insertar(db, id: 'c', numero: 3, diaContable: '2026-08-13');
      await _insertar(db, id: 'd', numero: 4, diaContable: '2026-08-16');
      await _insertar(db, id: 'e', numero: 5, diaContable: '2026-08-17');
    });

    test('la semana del 13 va del lunes 10 al domingo 16', () async {
      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.semana(_dia('2026-08-13')));

      expect(_numeros(filas)..sort(), <int>[2, 3, 4]);
    });

    test('el domingo anterior y el lunes siguiente quedan afuera', () async {
      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.semana(_dia('2026-08-13')));

      expect(_numeros(filas), isNot(contains(1)), reason: 'el domingo 9 es de la anterior');
      expect(_numeros(filas), isNot(contains(5)), reason: 'el lunes 17 es de la siguiente');
    });
  });

  group('el filtro por mes y por año', () {
    setUp(() async {
      await _insertar(db, id: 'a', numero: 1, diaContable: '2025-12-31');
      await _insertar(db, id: 'b', numero: 2, diaContable: '2026-07-31');
      await _insertar(db, id: 'c', numero: 3, diaContable: '2026-08-01');
      await _insertar(db, id: 'd', numero: 4, diaContable: '2026-08-31');
      await _insertar(db, id: 'e', numero: 5, diaContable: '2026-09-01');
    });

    test('el mes toma sus dos extremos y ninguno de los vecinos', () async {
      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.mes(_dia('2026-08-15')));

      expect(_numeros(filas)..sort(), <int>[3, 4],
          reason: 'el 31 de julio y el 1 de septiembre son de otros meses');
    });

    test('el año no toma el 31 de diciembre anterior', () async {
      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.anio(_dia('2026-06-01')));

      expect(_numeros(filas)..sort(), <int>[2, 3, 4, 5]);
      expect(_numeros(filas), isNot(contains(1)));
    });
  });

  group('el borde de las 22:00', () {
    setUp(() async {
      await _insertar(
        db,
        id: 'tarde',
        numero: 1,
        fechaHora: DateTime.utc(2026, 8, 10, 22, 30),
        diaContable: DiaContable.deEmision(DateTime.utc(2026, 8, 10, 22, 30)).texto,
      );
    });

    test('el día contable de esa venta es el martes, no el lunes', () async {
      final List<Map<String, Object?>> fila =
          await db.query('documentos', columns: <String>['dia_contable']);

      expect(fila.single['dia_contable'], '2026-08-11',
          reason: 'si esto no es el martes, el resto de este grupo no prueba nada');
    });

    test('no aparece en el lunes', () async {
      expect(await repositorio.facturasDe(Periodo.dia(_dia('2026-08-10'))), isEmpty);
    });

    test('aparece en el martes', () async {
      expect(_numeros(await repositorio.facturasDe(Periodo.dia(_dia('2026-08-11')))),
          <int>[1]);
    });
  });

  group('solo facturas', () {
    setUp(() async {
      await _insertar(db, id: 'f', numero: 1, diaContable: '2026-08-13');

      await _insertar(db,
          id: 'c',
          numero: 1,
          diaContable: '2026-08-13',
          tipo: 'COTIZACION',
          serie: SerieDeNumeracion.cotizaciones);
    });

    test('una cotización del mismo período no aparece', () async {
      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')));

      expect(filas, hasLength(1));
      expect(filas.single.id, 'f');
    });
  });

  group('el estado no filtra', () {
    test('una factura anulada aparece, con su estado a la vista', () async {
      await _insertar(db, id: 'viva', numero: 1, diaContable: '2026-08-13');
      await _insertar(db, id: 'anulada', numero: 2, diaContable: '2026-08-13',
          estado: EstadoDeFactura.anulada.clave);

      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')));

      expect(filas, hasLength(2));
      expect(
        filas.map((ResumenDeFactura r) => r.estado).toSet(),
        <EstadoDeFactura>{EstadoDeFactura.pagada, EstadoDeFactura.anulada},
      );
    });
  });

  group('lo que trae cada fila', () {
    test('número con su serie, fecha, cliente, estado y total', () async {
      const String uuid = 'b1e6c0d4-7f2a-4c19-9a3e-5d8f0a1b2c34';
      await _insertarCliente(db, id: uuid, codigo: 1, nombre: 'Ana Pérez');
      await _insertar(
        db,
        id: 'x',
        numero: 8001,
        diaContable: '2026-08-13',
        clienteId: uuid,
        total: 54000,
        fechaHora: DateTime.utc(2026, 8, 13, 10, 15),
      );

      final ResumenDeFactura r =
          (await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')))).single;

      expect(r.id, 'x');
      expect(r.numero, const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001));
      expect('${r.numero}', 'F-8001', reason: 'el prefijo se arma al presentar');

      expect(r.fechaHora, DateTime.utc(2026, 8, 13, 10, 15));
      expect(r.diaContable, _dia('2026-08-13'));
      expect(r.cliente, 'Ana Pérez');
      expect(r.estado, EstadoDeFactura.pagada);
      expect(r.total, Colones.de(54000));
    });

    test('una venta sin cliente vuelve con el cliente en nulo', () async {
      await _insertar(db, id: 'x', numero: 1, diaContable: '2026-08-13');

      final ResumenDeFactura r =
          (await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')))).single;

      expect(r.cliente, isNull);
    });
  });

  group('el orden', () {
    test('de la más reciente a la más vieja', () async {
      await _insertar(db, id: 'a', numero: 1, diaContable: '2026-08-11');
      await _insertar(db, id: 'b', numero: 2, diaContable: '2026-08-13');
      await _insertar(db, id: 'c', numero: 3, diaContable: '2026-08-12');

      final List<ResumenDeFactura> filas =
          await repositorio.facturasDe(Periodo.mes(_dia('2026-08-01')));

      expect(_numeros(filas), <int>[2, 3, 1]);
    });

    test('dentro del mismo día, el número más alto primero', () async {
      await _insertar(db, id: 'a', numero: 10, diaContable: '2026-08-13');
      await _insertar(db, id: 'b', numero: 12, diaContable: '2026-08-13');
      await _insertar(db, id: 'c', numero: 11, diaContable: '2026-08-13');

      expect(_numeros(await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')))),
          <int>[12, 11, 10]);
    });
  });

  group('el período vacío', () {
    test('devuelve una lista vacía y no lanza', () async {
      await _insertar(db, id: 'a', numero: 1, diaContable: '2026-08-13');

      expect(await repositorio.facturasDe(Periodo.dia(_dia('2026-08-20'))), isEmpty);
    });

    test('una base sin ninguna factura tampoco lanza', () async {
      expect(await repositorio.facturasDe(Periodo.anio(_dia('2026-01-01'))), isEmpty);
    });
  });

  group('una sola consulta, y sobre el índice', () {
    late _BaseQueCuenta contadora;
    late RepositorioDocumentos conConteo;

    setUp(() async {
      for (int i = 1; i <= 40; i++) {
        await _insertar(db,
            id: 'f$i',
            numero: i,
            diaContable: '2026-08-${(i % 28 + 1).toString().padLeft(2, '0')}');
      }
      contadora = _BaseQueCuenta(db);
      conConteo = RepositorioDocumentosSqlite(contadora);
    });

    test('cuarenta facturas salen de una sola consulta', () async {
      final List<ResumenDeFactura> filas =
          await conConteo.facturasDe(Periodo.mes(_dia('2026-08-15')));

      expect(filas, hasLength(40), reason: 'si esto no trae todo, el conteo no dice nada');
      expect(contadora.consultas, 1,
          reason: 'Un listado que llamara porId por fila haría 3N: acá serían 121.');
    });

    test('un período vacío tampoco hace más de una', () async {
      await conConteo.facturasDe(Periodo.dia(_dia('2027-01-01')));

      expect(contadora.consultas, 1);
    });

    test('el motor usa idx_documentos_dia_contable', () async {
      await conConteo.facturasDe(Periodo.mes(_dia('2026-08-15')));

      final List<Map<String, Object?>> plan = await db.rawQuery(
        'EXPLAIN QUERY PLAN ${contadora.crudo}',
        contadora.argumentos,
      );
      final String detalle =
          plan.map((Map<String, Object?> f) => f['detail']).join(' · ');

      expect(detalle, contains('idx_documentos_dia_contable'),
          reason: 'El índice existe desde la historia y su comentario nombra a esta '
              'historia. Si el motor no lo usa, el requisito no funcional se apoya en un recorrido '
              'completo de la tabla.\n\nPlan: $detalle');
    });
  });

  group('el viaje de ida y vuelta por el camino real', () {
    test('una factura guardada por el repositorio se lista igual', () async {
      final EjecutorDeTransacciones ejecutor =
          EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
      final Factura factura = Factura(
        id: 'real-1',
        numero:
            const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8002),
        fechaHora: DateTime.utc(2026, 8, 13, 9, 0),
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
        diaContable: _dia('2026-08-13'),
        estado: EstadoDeFactura.pagada,
        pagos: <PagoEfectivo>[
          PagoEfectivo(
            id: 'p-1',
            monto: Colones.de(30000),
            fechaHora: DateTime.utc(2026, 8, 13, 9, 0),
            efectivoEntregado: Colones.de(30000),
          ),
        ],
      );

      await ejecutor.en((UnidadDeTrabajo uow) async {
        await repositorio.guardar(factura, uow);
      });

      final ResumenDeFactura r =
          (await repositorio.facturasDe(Periodo.dia(_dia('2026-08-13')))).single;

      expect(r.id, 'real-1');
      expect('${r.numero}', 'F-8002');
      expect(r.total, factura.total);
      expect(r.fechaHora, factura.fechaHora);
      expect(r.diaContable, factura.diaContable);
    });
  });

  group('el papel se produce de lo guardado', () {
    test('una factura con descuentos da el mismo papel leída de la base', () async {
      final EjecutorDeTransacciones ejecutor =
          EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
      final Factura enMemoria = Factura(
        id: 'con-descuentos',
        numero:
            const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8003),
        fechaHora: DateTime.utc(2026, 8, 13, 9, 0),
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
            descuento: DescuentoPorcentaje(10),
          ),
          LineaProducto(
            id: 'l-2',
            orden: 2,
            descripcion: 'Sudadera',
            cantidad: 1,
            precioUnitario: Colones.de(23000),
            descuento: const SinDescuento(),
          ),
        ],
        descuentoTotal: DescuentoPorcentaje(10),
        diaContable: _dia('2026-08-13'),
        estado: EstadoDeFactura.pagada,
        pagos: <PagoEfectivo>[
          PagoEfectivo(
            id: 'p-1',
            monto: Colones.de(45000),
            fechaHora: DateTime.utc(2026, 8, 13, 9, 0),
            efectivoEntregado: Colones.de(50000),
          ),
        ],
      );

      await ejecutor.en((UnidadDeTrabajo uow) async {
        await repositorio.guardar(enMemoria, uow);
      });

      final Factura? leida = await repositorio.porId('con-descuentos');
      expect(leida, isNotNull);

      final GeneradorPdfImpreso generador = GeneradorPdfImpreso();
      final Uint8List papelDeLaBase = await generador.generar(leida!, null, null);
      final Uint8List papelEnMemoria = await generador.generar(enMemoria, null, null);

      expect(papelDeLaBase.length, papelEnMemoria.length,
          reason: 'El papel de la factura leída de la base tiene que decir lo mismo que el de '
              'la factura en memoria. Si no, la base perdió algo que el papel imprime — y '
              'como el PDF no se guarda, esa pérdida no tendría de dónde recuperarse.');

      expect(leida.total, Colones.de(45000));
    });
  });
}
