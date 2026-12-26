import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_ventas_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/venta_exportada.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final Periodo _septiembre = Periodo.mes(DiaContable.deTexto('2026-09-15'));

int _millis(DateTime momento) => momento.millisecondsSinceEpoch;

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late RegistroDeVentasSqlite registro;
  int correlativo = 0;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: Esquema.opciones);
    registro = RegistroDeVentasSqlite(db);
    correlativo = 0;
    await db.insert('usuarios', <String, Object?>{
      'id': 'id-vendedora',
      'nombre': 'Gabriela',
      'rol': 'colaboradora',
      'algoritmo': 'x',
      'iteraciones': 1,
      'sal': Uint8List(1),
      'hash': Uint8List(1),
    });
    await db.insert('clientes', <String, Object?>{
      'id': 'c-1',
      'codigo': 7,
      'nombre': 'Ana Ficticia',
      'whatsapp': '8888-0000',
      'correo': 'ana@ejemplo.test',
      'creado_en': 0,
    });
  });

  tearDown(() async => db.close());

  Future<void> documento(
    String id, {
    int numero = 1,
    String? dia = '2026-09-06',
    String tipo = 'FACTURA',
    String serie = 'factura',
    String estado = 'PAGADA',
    int total = 10000,
    int descuentoDelTotal = 0,
    String? cliente,
    DateTime? momento,
  }) =>
      db.insert('documentos', <String, Object?>{
        'id': id,
        'tipo': tipo,
        'serie': serie,
        'numero': numero,
        'cliente_id': cliente,
        'usuario_id': 'id-vendedora',
        'dispositivo_id': 'eq-1',
        'fecha_hora': _millis(momento ?? DateTime(2026, 9, 6, 10, 30)),
        'dia_contable': dia,
        'estado': estado,
        'subtotal': total + descuentoDelTotal,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': descuentoDelTotal,
        'total': total,
      });

  Future<void> linea(String documentoId, {String tipo = 'PRODUCTO', int subtotal = 1000,
      int descuento = 0}) {
    correlativo++;
    return db.insert('lineas_documento', <String, Object?>{
      'id': 'l-$correlativo',
      'documento_id': documentoId,
      'orden': correlativo,
      'tipo': tipo,
      'descripcion': 'Artículo ficticio',
      'cantidad': 1,
      'precio_unitario': subtotal + descuento,
      'tipo_descuento': 'NINGUNO',
      'valor_descuento': 0,
      'monto_descuento': descuento,
      'subtotal': subtotal,
    });
  }

  Future<void> pago(String documentoId, int monto, {String forma = 'EFECTIVO'}) {
    correlativo++;
    return db.insert('pagos', <String, Object?>{
      'id': 'p-$correlativo',
      'documento_id': documentoId,
      'orden': correlativo,
      'forma': forma,
      'monto': monto,

      'efectivo_entregado': forma == 'EFECTIVO' ? monto + 500 : null,
      'fecha_hora': _millis(DateTime(2026, 9, 6, 10, 30)),
    });
  }

  Future<void> cuenta(String documentoId, {required int saldo, String estado = 'ABIERTA'}) =>
      db.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'k-$documentoId',
        'documento_id': documentoId,
        'cliente_id': 'c-1',
        'monto_original': saldo,
        'saldo': saldo,
        'estado': estado,
      });

  Future<void> abono(String documentoId, int monto, {String forma = 'SINPE'}) {
    correlativo++;
    return db.insert('abonos', <String, Object?>{
      'id': 'a-$correlativo',
      'cuenta_id': 'k-$documentoId',
      'forma': forma,
      'monto': monto,
      'fecha_hora': _millis(DateTime(2026, 10, 2, 9)),
      'dia_contable': '2026-10-02',
    });
  }

  Future<void> anulacion(String documentoId, {String motivo = 'ERROR_DE_DIGITACION'}) =>
      db.insert('anulaciones', <String, Object?>{
        'id': 'n-$documentoId',
        'documento_id': documentoId,
        'usuario_id': 'id-vendedora',
        'motivo': motivo,
        'fecha_hora': 0,
      });

  Future<VentaExportada> unica() async {
    final List<VentaExportada> ventas = await registro.del(_septiembre);
    expect(ventas, hasLength(1));
    return ventas.single;
  }

  test('una fila por factura, del período, y ninguna cotización', () async {
    await documento('f-1', numero: 1);
    await documento('f-2', numero: 2, dia: '2026-09-30');
    await documento('f-3', numero: 3, dia: '2026-09-01');
    await documento('f-fuera', numero: 4, dia: '2026-10-01');

    await documento('c-1', numero: 1, tipo: 'COTIZACION', serie: 'cotizacion');

    final List<VentaExportada> ventas = await registro.del(_septiembre);

    expect(ventas.map((VentaExportada v) => v.numero.presentado),
        <String>['F-0003', 'F-0001', 'F-0002']);
  });

  test('dos pagos, tres líneas y dos abonos dan una fila con los montos justos', () async {
    await documento('f-1', estado: 'PAGADA', total: 20000, cliente: 'c-1', descuentoDelTotal: 700);
    await linea('f-1', subtotal: 9000, descuento: 300);
    await linea('f-1', subtotal: 9000, descuento: 200);
    await linea('f-1', tipo: 'ENVIO', subtotal: 2700, descuento: 300);
    await pago('f-1', 5000);
    await pago('f-1', 3000, forma: 'SINPE');
    await cuenta('f-1', saldo: 0, estado: 'SALDADA');
    await abono('f-1', 8000);
    await abono('f-1', 4000, forma: 'TRANSFERENCIA');

    final VentaExportada v = await unica();
    expect(v.total, Colones.de(20000));
    expect(v.descuento, Colones.de(1500));
    expect(v.envio, Colones.de(2700));
    expect(v.efectivo, Colones.de(5000));
    expect(v.sinpe, Colones.de(11000));
    expect(v.transferencia, Colones.de(4000));
    expect(v.pagado, Colones.de(20000));
    expect(v.saldo, Colones.cero);
  });

  test('las columnas de la venta: cliente, quien vendió, estado y día', () async {
    await documento('f-1', cliente: 'c-1', momento: DateTime(2026, 9, 6, 10, 30));

    final VentaExportada v = await unica();

    expect(v.codigoDeCliente, '0007');
    expect(v.cliente, 'Ana Ficticia');
    expect(v.vendio, 'Gabriela');
    expect(v.estado, EstadoDeFactura.pagada);
    expect(v.diaContable.texto, '2026-09-06');
    expect(v.fechaHora.isAtSameMomentAs(DateTime(2026, 9, 6, 10, 30)), isTrue);
    expect(v.motivoDeAnulacion, isNull);
  });

  test('la anulada sale marcada, con su motivo, sin saldo y sin contar', () async {
    await documento('f-1', estado: 'ANULADA', total: 10000, cliente: 'c-1');
    await pago('f-1', 2000);
    await cuenta('f-1', saldo: 8000, estado: 'ANULADA');
    await abono('f-1', 1000);
    await anulacion('f-1');

    final VentaExportada v = await unica();

    expect(v.estado, EstadoDeFactura.anulada);
    expect(v.motivoDeAnulacion, 'ERROR_DE_DIGITACION');
    expect(v.total, Colones.de(10000));
    expect(v.totalQueCuenta, Colones.cero);
    expect(v.saldo, isNull);

    expect(v.efectivo, isNull);
    expect(v.sinpe, isNull);
    expect(v.transferencia, isNull);
    expect(v.pagado, isNull);
  });

  test('la fiada dice pagado y saldo, y en toda no anulada suman el total', () async {
    await documento('f-1', numero: 1, estado: 'FIADA', total: 10000, cliente: 'c-1');
    await pago('f-1', 1000);
    await cuenta('f-1', saldo: 6000);
    await abono('f-1', 3000);
    await documento('f-2', numero: 2, total: 4000);
    await pago('f-2', 4000);

    final List<VentaExportada> ventas = await registro.del(_septiembre);

    expect(ventas, hasLength(2));
    expect(ventas.first.pagado, Colones.de(4000));
    expect(ventas.first.saldo, Colones.de(6000));
    expect(ventas.last.saldo, Colones.cero);
    for (final VentaExportada v in ventas) {
      expect(v.pagado! + v.saldo!, v.total, reason: v.numero.presentado);
    }
  });

  test('la suma de «Total que cuenta» es lo vendido del cierre, con anuladas en medio', () async {
    await documento('f-1', numero: 1, total: 10000);
    await documento('f-2', numero: 2, total: 7000, estado: 'ANULADA');
    await anulacion('f-2');
    await documento('f-3', numero: 3, total: 3000, estado: 'FIADA');
    await documento('f-4', numero: 4, total: 500, estado: 'EMITIDA', dia: '2026-09-30');

    final TotalDelPeriodo cierre = await RepositorioDocumentosSqlite(db).totalDe(_septiembre);
    final List<VentaExportada> ventas = await registro.del(_septiembre);

    expect(
      ventas.fold(Colones.cero, (Colones suma, VentaExportada v) => suma + v.totalQueCuenta),
      cierre.vendido,
    );
    expect(cierre.vendido, Colones.de(13500));
  });

  test('un período sin ventas no trae filas', () async {
    await documento('f-1', dia: '2026-10-01');

    expect(await registro.del(_septiembre), isEmpty);
  });

  test('una venta sin cliente registrado sale igual', () async {
    await documento('f-1');

    final VentaExportada v = await unica();

    expect(v.cliente, isNull);
    expect(v.codigoDeCliente, isNull);
  });

  test('una venta cuyo vendedor no está en el equipo sale igual', () async {
    await documento('f-1');
    await db.delete('usuarios');

    final VentaExportada v = await unica();

    expect(v.vendio, isNull);
  });

  test('la venta de las 22:30 trae su fecha real y el día contable siguiente', () async {
    final DateTime tarde = DateTime(2026, 8, 31, 22, 30);
    await documento('f-1',
        momento: tarde, dia: DiaContable.deEmision(tarde).texto);

    final VentaExportada v = await unica();

    expect(v.fechaHora.toLocal(), tarde);
    expect(v.diaContable.texto, '2026-09-01');
  });
}
