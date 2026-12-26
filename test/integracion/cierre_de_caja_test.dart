import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

/// El día que se consulta en casi todas las pruebas.
final DiaContable _hoy = DiaContable.deTexto('2026-09-06');
final DiaContable _ayer = DiaContable.deTexto('2026-09-05');

/// Las 22:30 del 5 de septiembre.
final DateTime _tarde = DateTime.utc(2026, 9, 5, 22, 30);

Future<Database> _abrir() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late RepositorioDocumentosSqlite documentos;

  setUp(() async {
    db = await _abrir();
    documentos = RepositorioDocumentosSqlite(db);
  });

  tearDown(() async => db.close());

  /// Siembra un documento directamente en la tabla.
  Future<void> sembrarDocumento({
    required String id,
    required int numero,
    String? diaContable,
    String tipo = Factura.claveDeTipo,
    String serie = 'factura',
    String estado = 'EMITIDA',
    int total = 45000,
    DateTime? fechaHora,
  }) =>
      db.insert('documentos', <String, Object?>{
        'id': id,
        'tipo': tipo,
        'serie': serie,
        'numero': numero,
        'usuario_id': 'id-rafael',
        'dispositivo_id': 'eq-1',
        'fecha_hora': (fechaHora ?? DateTime.utc(2026, 9, 6, 10)).millisecondsSinceEpoch,
        'dia_contable': diaContable,
        'estado': estado,
        'subtotal': total,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': total,
      });

  Future<void> sembrarPago({
    required String id,
    required String documentoId,
    required int monto,
    int orden = 1,
    int? entregado,
    FormaDePago forma = FormaDePago.efectivo,
  }) =>
      db.insert('pagos', <String, Object?>{
        'id': id,
        'documento_id': documentoId,
        'orden': orden,
        'forma': forma.clave,
        'monto': monto,
        'efectivo_entregado': entregado ?? monto,
        'fecha_hora': DateTime.utc(2026, 9, 6, 10).millisecondsSinceEpoch,
      });

  /// Una linea de documento.
  int ordenDeLinea = 0;

  Future<void> sembrarLinea({
    required String documentoId,
    required String descripcion,
    int cantidad = 1,
    String tipo = 'PRODUCTO',
    int precio = 10000,
  }) {
    ordenDeLinea++;
    return db.insert('lineas_documento', <String, Object?>{
      'id': 'l-$documentoId-$ordenDeLinea',
      'documento_id': documentoId,
      'orden': ordenDeLinea,
      'tipo': tipo,
      'descripcion': descripcion,
      'cantidad': cantidad,
      'precio_unitario': precio,
      'tipo_descuento': 'NINGUNO',
      'valor_descuento': 0,
      'monto_descuento': 0,
      'subtotal': precio * cantidad,
    });
  }

  Future<void> sembrarCuenta(String id, String documentoId, {String estado = 'ABIERTA'}) =>
      db.insert('cuentas_por_cobrar', <String, Object?>{
        'id': id,
        'documento_id': documentoId,
        'cliente_id': 'cli-1',
        'monto_original': 45000,
        'saldo': 30000,
        'estado': estado,
      });

  Future<void> sembrarAbono({
    required String id,
    required String cuentaId,
    required int monto,
    required String diaContable,
    FormaDePago forma = FormaDePago.sinpe,
  }) =>
      db.insert('abonos', <String, Object?>{
        'id': id,
        'cuenta_id': cuentaId,
        'forma': forma.clave,
        'monto': monto,
        'fecha_hora': DateTime.utc(2026, 9, 6, 11).millisecondsSinceEpoch,
        'dia_contable': diaContable,
      });

  group('cuántas facturas y cuánto se vendió', () {
    test('cuenta las facturas del día y suma sus totales', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto, total: 30000);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 2);
      expect(c.vendido, Colones.de(75000));
      expect(c.dia.texto, _hoy.texto);
    });

    test('las facturas de otro día no entran, ni en el conteo ni en la suma', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _ayer.texto, total: 90000);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 1);
      expect(c.vendido, Colones.de(45000));
    });

    test('una factura con VARIOS pagos se cuenta una sola vez', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 20000, orden: 1);
      await sembrarPago(id: 'p-2', documentoId: 'd-1', monto: 15000, orden: 2);
      await sembrarPago(id: 'p-3', documentoId: 'd-1', monto: 10000, orden: 3);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 1, reason: 'Una factura es una factura, tenga uno o tres pagos.');
      expect(c.vendido, Colones.de(45000));
      expect(c.recibido, Colones.de(45000), reason: 'Los tres pagos sí se suman: son tres.');
    });
  });

  group('el dinero recibido', () {
    test('suma los pagos de las facturas del día', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 45000);

      expect((await documentos.cierreDe(_hoy)).recibido, Colones.de(45000));
    });

    test('suma el MONTO del pago y no lo que el cliente entregó', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 45000, entregado: 50000);

      expect((await documentos.cierreDe(_hoy)).recibido, Colones.de(45000));
    });

    test('los pagos de una factura de otro día no entran', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _ayer.texto);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 90000);

      expect((await documentos.cierreDe(_hoy)).recibido, Colones.cero);
    });

    test('suma los abonos recibidos ESE día, aunque la venta sea de otro', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _ayer.texto);
      await sembrarCuenta('cxc-1', 'd-1');
      await sembrarAbono(id: 'ab-1', cuentaId: 'cxc-1', monto: 15000, diaContable: _hoy.texto);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.recibido, Colones.de(15000));
      expect(c.facturas, 0, reason: 'Un abono no es una venta: no suma al conteo ni a lo vendido.');
      expect(c.vendido, Colones.cero);
    });

    test('un abono de otro día no entra, aunque su factura sea de este', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarCuenta('cxc-1', 'd-1');
      await sembrarAbono(id: 'ab-1', cuentaId: 'cxc-1', monto: 15000, diaContable: _ayer.texto);

      expect(
        (await documentos.cierreDe(_hoy)).recibido,
        Colones.cero,
        reason: 'El abono cuenta en el día en que se recibe, no en el de la venta. '
            'La regla corre para los dos lados.',
      );
    });

    test('los pagos del día y los abonos del día se suman juntos', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 20000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _ayer.texto);
      await sembrarCuenta('cxc-1', 'd-2');
      await sembrarAbono(id: 'ab-1', cuentaId: 'cxc-1', monto: 15000, diaContable: _hoy.texto);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.recibido, Colones.de(35000));
      expect(c.vendido, Colones.de(45000), reason: 'Se fió parte: vendido y recibido difieren.');
    });
  });

  group('las cotizaciones no entran al cierre', () {
    test('una cotización queda fuera POR SU TIPO, y no por nada más', () async {
      await sembrarDocumento(
        id: 'c-1',
        numero: 5001,
        diaContable: _hoy.texto,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: EstadoDeFactura.emitida.clave,
        total: 90000,
      );
      await sembrarPago(id: 'p-1', documentoId: 'c-1', monto: 90000);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 0);
      expect(c.vendido, Colones.cero);
      expect(
        c.recibido,
        Colones.cero,
        reason: 'El requisito dice «ni del cierre de caja ni de los totales de venta»: un pago sobre '
            'una cotización tampoco entra a la caja.',
      );
    });

    test('una cotización con día nulo tampoco, que es como nacen de verdad', () async {
      await sembrarDocumento(
        id: 'c-1',
        numero: 5001,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'ENTREGADA',
      );

      expect((await documentos.cierreDe(_hoy)).facturas, 0);
    });
  });

  group('El estado: la lista blanca, y no la ausencia de filtro', () {
    test('los tres estados vigentes SÍ cuentan', () async {
      const List<EstadoDeFactura> vigentes = <EstadoDeFactura>[
        EstadoDeFactura.emitida,
        EstadoDeFactura.pagada,
        EstadoDeFactura.fiada,
      ];
      for (final (int i, EstadoDeFactura e) in vigentes.indexed) {
        await sembrarDocumento(
          id: 'd-$i',
          numero: 8001 + i,
          diaContable: _hoy.texto,
          estado: e.clave,
          total: 10000,
        );
      }

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 3);
      expect(c.vendido, Colones.de(30000));
    });

    test('un estado que ninguna historia planea NO cuenta', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarDocumento(
        id: 'd-2',
        numero: 8002,
        diaContable: _hoy.texto,
        estado: 'NO_EXISTE',
        total: 90000,
      );
      await sembrarPago(id: 'p-1', documentoId: 'd-2', monto: 90000);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 1);
      expect(c.vendido, Colones.de(45000));
      expect(
        c.recibido,
        Colones.cero,
        reason: 'La lista blanca protege las dos cuentas: lo vendido y lo recibido. Un pago '
            'sobre una venta que no cuenta tampoco cuenta.',
      );
    });

    test('una anulada NO cuenta: la alarma que a cierreDe le faltaba', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarDocumento(
        id: 'd-2',
        numero: 8002,
        diaContable: _hoy.texto,
        estado: EstadoDeFactura.anulada.clave,
        total: 90000,
      );

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 1);
      expect(c.vendido, Colones.de(45000));
    });
  });

  group('el corte de las 22:00 se LEE, no se recalcula', () {
    test('una venta de las 22:30 cae en el cierre del día siguiente', () async {
      await sembrarDocumento(
        id: 'd-1',
        numero: 8001,
        diaContable: DiaContable.deEmision(_tarde).texto,
        fechaHora: _tarde,
        total: 45000,
      );

      expect((await documentos.cierreDe(_hoy)).facturas, 1);
      expect(
        (await documentos.cierreDe(_ayer)).facturas,
        0,
        reason: 'El día del instante es el 5 y el día contable es el 6. Si la consulta '
            'recalculara, esta venta aparecería acá.',
      );
    });
  });

  group('un día sin ventas', () {
    test('devuelve el cierre en cero, no un nulo ni una excepción', () async {
      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 0);
      expect(c.vendido, Colones.cero);
      expect(c.recibido, Colones.cero);
      expect(c.dia.texto, _hoy.texto);
    });

    test('con datos de OTROS días también, que es el caso que de verdad pasa', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _ayer.texto);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 45000);

      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(c.facturas, 0);
      expect(c.vendido, Colones.cero);
      expect(c.recibido, Colones.cero);
    });
  });

  group('el cierre de un día anterior', () {
    test('sale con lo de ese día, sin que lo de hoy lo toque', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _ayer.texto, total: 30000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 30000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto, total: 90000);

      final CierreCaja ayer = await documentos.cierreDe(_ayer);

      expect(ayer.facturas, 1);
      expect(ayer.vendido, Colones.de(30000));
      expect(ayer.recibido, Colones.de(30000));
      expect(ayer.dia.texto, _ayer.texto);
    });
  });

  group('totalDe, el agregado de un rango', () {
    test('suma los tres números de un rango de varios días', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _ayer.texto, total: 45000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto, total: 30000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 45000);

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.facturas, 2);
      expect(t.vendido, Colones.de(75000));
      expect(t.recibido, Colones.de(45000));
      expect(t.periodo.granularidad, Granularidad.mes);
    });

    test('los días fuera del rango no entran', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: '2026-10-01', total: 999000);

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.facturas, 1);
      expect(t.vendido, Colones.de(45000));
    });

    test('los DOS extremos del rango entran: es cerrado de los dos lados', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-09-01', total: 10000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: '2026-09-30', total: 20000);

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.facturas, 2);
      expect(t.vendido, Colones.de(30000));
    });

    test('una factura con TRES pagos no se cuenta tres veces', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 15000);
      await sembrarPago(id: 'p-2', documentoId: 'd-1', monto: 15000, orden: 2);
      await sembrarPago(id: 'p-3', documentoId: 'd-1', monto: 15000, orden: 3);

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.facturas, 1, reason: 'Una factura es una factura, tenga uno o tres pagos.');
      expect(t.vendido, Colones.de(45000), reason: 'Y su total se suma una sola vez.');
      expect(t.recibido, Colones.de(45000));
    });

    test('las cotizaciones quedan fuera aunque tengan día contable', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarDocumento(
        id: 'c-1',
        numero: 1,
        diaContable: _hoy.texto,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'VIGENTE',
        total: 999000,
      );

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.facturas, 1);
      expect(t.vendido, Colones.de(45000));
    });

    test('un estado fuera de la lista blanca no suma', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarDocumento(
        id: 'd-2',
        numero: 8002,
        diaContable: _hoy.texto,
        estado: EstadoDeFactura.anulada.clave,
        total: 999000,
      );

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.facturas, 1);
      expect(t.vendido, Colones.de(45000));
    });

    test('los abonos entran por SU día contable y no por el de la venta', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _ayer.texto, total: 45000);
      await sembrarCuenta('cta-1', 'd-1');
      await sembrarAbono(id: 'ab-1', cuentaId: 'cta-1', monto: 15000, diaContable: _hoy.texto);

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.vendido, Colones.de(45000));
      expect(t.recibido, Colones.de(15000));
    });

    test('un abono FUERA del rango no entra, aunque su venta esté adentro', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarCuenta('cta-1', 'd-1');
      await sembrarAbono(id: 'ab-1', cuentaId: 'cta-1', monto: 15000, diaContable: '2026-10-02');

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.mes(_hoy));

      expect(t.recibido, Colones.cero);
    });

    test('un período sin nada devuelve ceros, no un nulo', () async {
      final TotalDelPeriodo t = await documentos.totalDe(Periodo.anio(_hoy));

      expect(t.facturas, 0);
      expect(t.vendido, Colones.cero);
      expect(t.recibido, Colones.cero);
      expect(t.periodo.desde.texto, '2026-01-01', reason: 'Y sigue nombrando el período.');
    });

    test('la semana va de lunes a domingo, no siete días hacia atrás', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-08-31', total: 10000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: '2026-09-06', total: 20000);
      await sembrarDocumento(id: 'd-3', numero: 8003, diaContable: '2026-08-30', total: 999000);

      final TotalDelPeriodo t = await documentos.totalDe(Periodo.semana(_hoy));

      expect(t.facturas, 2);
      expect(t.vendido, Colones.de(30000));
    });
  });

  group('serieMensualDe, una fila por mes', () {
    test('devuelve SIEMPRE doce meses, en orden, aunque solo dos tengan ventas', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-02-10', total: 10000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: '2026-09-06', total: 20000);

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie, hasLength(12));
      expect(serie.first.periodo.desde.texto, '2026-01-01');
      expect(serie.last.periodo.hasta.texto, '2026-12-31');
      expect(serie[0].facturas, 0);
      expect(serie[1].vendido, Colones.de(10000));
      expect(serie[8].vendido, Colones.de(20000));
    });

    test('cada mes lleva SUS tres números, y no los del vecino', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-03-05', total: 10000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: '2026-03-20', total: 5000);
      await sembrarDocumento(id: 'd-3', numero: 8003, diaContable: '2026-04-01', total: 70000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 10000);

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie[2].facturas, 2);
      expect(serie[2].vendido, Colones.de(15000));
      expect(serie[2].recibido, Colones.de(10000));
      expect(serie[3].facturas, 1);
      expect(serie[3].vendido, Colones.de(70000));
      expect(serie[3].recibido, Colones.cero);
    });

    test('el último día de un mes y el primero del siguiente caen en meses distintos', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-05-31', total: 10000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: '2026-06-01', total: 20000);

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie[4].vendido, Colones.de(10000));
      expect(serie[5].vendido, Colones.de(20000));
    });

    test('un abono de enero NO cae en el mes de la venta que lo originó', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-02-10', total: 45000);
      await sembrarCuenta('cta-1', 'd-1');
      await sembrarAbono(id: 'ab-1', cuentaId: 'cta-1', monto: 15000, diaContable: '2026-01-20');

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie[0].recibido, Colones.de(15000), reason: 'Enero, que es cuando entró la plata.');
      expect(serie[1].recibido, Colones.cero, reason: 'Febrero vendió, pero no cobró nada.');
      expect(serie[1].vendido, Colones.de(45000));
    });

    test('los meses de OTRO año no entran en la serie', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-09-06', total: 20000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: '2025-09-06', total: 999000);

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie[8].vendido, Colones.de(20000));
      expect(
        serie.fold<int>(0, (int a, TotalDelPeriodo t) => a + t.vendido.monto),
        20000,
        reason: 'Nada de 2025 se filtró en la serie de 2026.',
      );
    });

    test('un año entero sin ventas devuelve doce ceros, no una lista vacía', () async {
      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie, hasLength(12));
      expect(serie.every((TotalDelPeriodo t) => t.facturas == 0), isTrue);
      expect(serie.every((TotalDelPeriodo t) => t.vendido == Colones.cero), isTrue);
    });

    test('la serie respeta el requisito y la lista blanca, igual que el agregado', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-09-06', total: 20000);
      await sembrarDocumento(
        id: 'c-1',
        numero: 1,
        diaContable: '2026-09-06',
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'VIGENTE',
        total: 999000,
      );

      await sembrarDocumento(
        id: 'd-2',
        numero: 8002,
        diaContable: '2026-09-06',
        estado: EstadoDeFactura.anulada.clave,
        total: 999000,
      );

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie[8].facturas, 1);
      expect(serie[8].vendido, Colones.de(20000));
    });
  });

  group('ingresosPorFormaDe, por dónde entró el dinero', () {
    test('suma por forma, y las tres vuelven aunque una no se haya usado', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 75000);
      await sembrarPago(
          id: 'p-1', documentoId: 'd-1', monto: 45000, forma: FormaDePago.efectivo);
      await sembrarPago(
          id: 'p-2', documentoId: 'd-1', monto: 30000, orden: 2, forma: FormaDePago.sinpe);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.montoDe(FormaDePago.efectivo), Colones.de(45000));
      expect(i.montoDe(FormaDePago.sinpe), Colones.de(30000));
      expect(i.montoDe(FormaDePago.transferencia), Colones.cero);
      expect(i.total, Colones.de(75000));
    });

    test('una venta MIXTA reparte cada porción en su forma', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 60000);
      await sembrarPago(
          id: 'p-1', documentoId: 'd-1', monto: 10000, forma: FormaDePago.efectivo);
      await sembrarPago(
          id: 'p-2', documentoId: 'd-1', monto: 20000, orden: 2, forma: FormaDePago.sinpe);
      await sembrarPago(
          id: 'p-3',
          documentoId: 'd-1',
          monto: 30000,
          orden: 3,
          forma: FormaDePago.transferencia);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.montoDe(FormaDePago.efectivo), Colones.de(10000));
      expect(i.montoDe(FormaDePago.sinpe), Colones.de(20000));
      expect(i.montoDe(FormaDePago.transferencia), Colones.de(30000));
    });

    test('cuenta `monto` y NO `efectivo_entregado`: lo entregado trae el vuelto', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 24000);
      await sembrarPago(
        id: 'p-1',
        documentoId: 'd-1',
        monto: 24000,
        entregado: 25000,
        forma: FormaDePago.efectivo,
      );

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.montoDe(FormaDePago.efectivo), Colones.de(24000));
      expect(i.total, Colones.de(24000));
    });

    test('los abonos entran por SU forma, sumados con los pagos de esa forma', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 45000, forma: FormaDePago.sinpe);
      await sembrarCuenta('cta-1', 'd-1');
      await sembrarAbono(
          id: 'ab-1',
          cuentaId: 'cta-1',
          monto: 5000,
          diaContable: _hoy.texto,
          forma: FormaDePago.sinpe);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.montoDe(FormaDePago.sinpe), Colones.de(50000));
    });

    test('un abono FUERA del rango no entra, aunque su venta esté adentro', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarCuenta('cta-1', 'd-1');
      await sembrarAbono(
          id: 'ab-1', cuentaId: 'cta-1', monto: 5000, diaContable: '2026-08-31');

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.montoDe(FormaDePago.sinpe), Colones.cero);
    });

    test('solo abonos y ninguna venta: el desglose NO queda vacío', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-07-10', total: 45000);
      await sembrarCuenta('cta-1', 'd-1');
      await sembrarAbono(
          id: 'ab-1',
          cuentaId: 'cta-1',
          monto: 8000,
          diaContable: _hoy.texto,
          forma: FormaDePago.transferencia);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.montoDe(FormaDePago.transferencia), Colones.de(8000));
      expect(i.total, Colones.de(8000));
    });

    test('las cotizaciones quedan fuera aunque tengan día contable', () async {
      await sembrarDocumento(
        id: 'c-1',
        numero: 1,
        diaContable: _hoy.texto,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'VIGENTE',
        total: 999000,
      );
      await sembrarPago(
          id: 'p-1', documentoId: 'c-1', monto: 999000, forma: FormaDePago.efectivo);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.total, Colones.cero);
    });

    test('un estado fuera de la lista no suma', () async {
      await sembrarDocumento(
        id: 'd-1',
        numero: 8001,
        diaContable: _hoy.texto,
        estado: EstadoDeFactura.anulada.clave,
        total: 999000,
      );
      await sembrarPago(
          id: 'p-1', documentoId: 'd-1', monto: 999000, forma: FormaDePago.efectivo);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.mes(_hoy));

      expect(i.total, Colones.cero);
    });

    test('un período sin ingresos devuelve las TRES en cero, con su período', () async {
      final Periodo mes = Periodo.mes(_hoy);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(mes);

      expect(i.periodo, mes);
      for (final FormaDePago f in FormaDePago.values) {
        expect(i.montoDe(f), Colones.cero);
      }
    });

    test('sirve al DÍA igual que al rango: `Periodo.dia` es BETWEEN d AND d', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 45000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _ayer.texto, total: 30000);
      await sembrarPago(id: 'p-2', documentoId: 'd-2', monto: 30000);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.dia(_hoy));

      expect(i.montoDe(FormaDePago.efectivo), Colones.de(45000));
    });
  });

  group('el criterio de aceptación, la invariante que sostiene la historia', () {
    /// Siembra un período con las tres formas, fiado y un abono de una venta vieja.
    Future<void> sembrarUnPeriodoCompleto() async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 75000);
      await sembrarPago(
          id: 'p-1', documentoId: 'd-1', monto: 45000, forma: FormaDePago.efectivo);
      await sembrarPago(
          id: 'p-2', documentoId: 'd-1', monto: 30000, orden: 2, forma: FormaDePago.sinpe);

      await sembrarDocumento(
          id: 'd-2', numero: 8002, diaContable: _hoy.texto, estado: 'FIADA', total: 50000);
      await sembrarCuenta('cta-2', 'd-2');

      await sembrarDocumento(id: 'd-3', numero: 8003, diaContable: '2026-07-02', total: 40000);
      await sembrarCuenta('cta-3', 'd-3');
      await sembrarAbono(
          id: 'ab-1',
          cuentaId: 'cta-3',
          monto: 12000,
          diaContable: _hoy.texto,
          forma: FormaDePago.transferencia);
    }

    test('la suma del desglose ES el `recibido` de totalDe', () async {
      await sembrarUnPeriodoCompleto();
      final Periodo mes = Periodo.mes(_hoy);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(mes);
      final TotalDelPeriodo t = await documentos.totalDe(mes);

      expect(i.total, t.recibido);
      expect(i.total, Colones.de(87000));
    });

    test('y también es el `recibido` de cierreDe, que va por otra consulta', () async {
      await sembrarUnPeriodoCompleto();

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(Periodo.dia(_hoy));
      final CierreCaja c = await documentos.cierreDe(_hoy);

      expect(i.total, c.recibido);
    });

    test('la invariante NO es trivial: lo vendido y lo recibido no son el mismo número',
        () async {
      await sembrarUnPeriodoCompleto();
      final Periodo mes = Periodo.mes(_hoy);

      final TotalDelPeriodo t = await documentos.totalDe(mes);
      final IngresosPorForma i = await documentos.ingresosPorFormaDe(mes);

      expect(t.vendido, Colones.de(125000));
      expect(i.total, isNot(t.vendido));
      expect(i.total, t.recibido);
    });
  });

  group('loMasVendidoDe, qué se vende más', () {
    List<String> descripciones(LoMasVendido r) =>
        r.articulos.map((ArticuloVendido a) => a.descripcion).toList();

    test('suma las cantidades de varias facturas y ordena de mayor a menor', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-1', descripcion: 'tenis', cantidad: 2);
      await sembrarLinea(documentoId: 'd-1', descripcion: 'gorra', cantidad: 1);
      await sembrarLinea(documentoId: 'd-2', descripcion: 'tenis', cantidad: 3);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(descripciones(r), <String>['tenis', 'gorra']);
      expect(r.articulos.first.cantidad, 5);
    });

    test('cuenta unidades y no renglones: una línea de 7 vale 7', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-1', descripcion: 'media', cantidad: 7);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-2', descripcion: 'gorra', cantidad: 3);
      await sembrarLinea(documentoId: 'd-2', descripcion: 'gorra', cantidad: 3);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(descripciones(r), <String>['media', 'gorra']);
      expect(r.articulos.first.cantidad, 7);
      expect(r.articulos.last.cantidad, 6);
    });

    test('«café» y «cafe» de dos facturas distintas caen en un solo renglón', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-1', descripcion: 'café', cantidad: 3);
      await sembrarLinea(documentoId: 'd-2', descripcion: 'cafe', cantidad: 2);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(r.articulos, hasLength(1));
      expect(r.articulos.single.cantidad, 5);
      expect(r.articulos.single.descripcion, 'café');
    });

    test('el producto y el servicio conviven, cada uno diciendo cuál es', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-1', descripcion: 'ruedo', cantidad: 4, tipo: 'SERVICIO');
      await sembrarLinea(documentoId: 'd-1', descripcion: 'tenis', cantidad: 1);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(r.articulos.first.tipo, TipoDeArticulo.servicio);
      expect(r.articulos.last.tipo, TipoDeArticulo.producto);
    });

    test('los envíos NO aparecen, y el filtro está en la consulta', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      await sembrarLinea(
          documentoId: 'd-1', descripcion: 'Envío a domicilio', cantidad: 9, tipo: 'ENVIO');
      await sembrarLinea(documentoId: 'd-1', descripcion: 'tenis', cantidad: 1);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(descripciones(r), <String>['tenis']);
    });

    test('las cotizaciones quedan fuera, y acá ese filtro es la ÚNICA defensa', () async {
      await sembrarDocumento(
        id: 'c-1',
        numero: 8001,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'VIGENTE',
        diaContable: _hoy.texto,
      );
      await sembrarLinea(documentoId: 'c-1', descripcion: 'cotizado', cantidad: 50);
      await sembrarDocumento(id: 'd-1', numero: 8002, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-1', descripcion: 'vendido', cantidad: 1);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(descripciones(r), <String>['vendido']);
    });

    test('el día contable filtra: una venta de otro mes no entra', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-08-31');
      await sembrarLinea(documentoId: 'd-1', descripcion: 'de agosto', cantidad: 9);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-2', descripcion: 'de setiembre', cantidad: 1);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(descripciones(r), <String>['de setiembre']);
    });

    test('un estado que no está en la lista no suma — y esta prueba fue la que avisó', () async {
      await sembrarDocumento(
          id: 'd-1', numero: 8001, diaContable: _hoy.texto, estado: EstadoDeFactura.anulada.clave);
      await sembrarLinea(documentoId: 'd-1', descripcion: 'anulado', cantidad: 9);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: _hoy.texto);
      await sembrarLinea(documentoId: 'd-2', descripcion: 'vigente', cantidad: 1);

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(descripciones(r), <String>['vigente']);
    });

    test('un período sin ventas devuelve la lista vacía con su período', () async {
      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(r.articulos, isEmpty);
      expect(r.periodo, Periodo.mes(_hoy));
    });

    test('corta en diez aunque haya más artículos distintos', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto);
      for (int i = 0; i < 14; i++) {
        await sembrarLinea(documentoId: 'd-1', descripcion: 'articulo $i', cantidad: 20 - i);
      }

      final LoMasVendido r = await documentos.loMasVendidoDe(Periodo.mes(_hoy));

      expect(r.articulos, hasLength(10));
    });
  });

  group('una anulada sale de las consultas, lo cobrado incluido', () {
    /// Una venta vigente de ₡45 000 cobrada en efectivo y una anulada de ₡90 000 cobrada por SINPE,
    /// las dos de hoy.
    Future<void> sembrarVentaYAnulada() async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: _hoy.texto, total: 45000);
      await sembrarPago(id: 'p-1', documentoId: 'd-1', monto: 45000);
      await sembrarDocumento(
        id: 'd-2',
        numero: 8002,
        diaContable: _hoy.texto,
        estado: EstadoDeFactura.anulada.clave,
        total: 90000,
      );
      await sembrarPago(id: 'p-2', documentoId: 'd-2', monto: 90000, forma: FormaDePago.sinpe);
    }

    test('cierreDe · lo recibido es solo lo de la venta vigente', () async {
      await sembrarVentaYAnulada();

      expect((await documentos.cierreDe(_hoy)).recibido, Colones.de(45000));
    });

    test('totalDe · lo mismo en el rango', () async {
      await sembrarVentaYAnulada();

      expect((await documentos.totalDe(Periodo.mes(_hoy))).recibido, Colones.de(45000));
    });

    test('serieMensualDe · lo mismo en el mes', () async {
      await sembrarVentaYAnulada();

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie[8].recibido, Colones.de(45000));
    });

    test('ingresosPorFormaDe · la anulada sale del desglose, y el criterio de aceptación de la historia sigue en pie',
        () async {
      await sembrarVentaYAnulada();
      final Periodo dia = Periodo.dia(_hoy);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(dia);

      expect(i.total, Colones.de(45000));
      expect(i.total, (await documentos.totalDe(dia)).recibido);
      expect(i.total, (await documentos.cierreDe(_hoy)).recibido);
    });

    test('anular una venta de un mes anterior baja ESE mes, sin recalcular nada guardado',
        () async {
      const String agosto = '2026-08-14';
      final Periodo delMes = Periodo.mes(DiaContable.deTexto(agosto));
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: agosto, total: 30000);
      await sembrarDocumento(id: 'd-2', numero: 8002, diaContable: agosto, total: 20000);
      expect((await documentos.totalDe(delMes)).vendido, Colones.de(50000));

      await db.update(
        'documentos',
        <String, Object?>{'estado': EstadoDeFactura.anulada.clave},
        where: 'id = ?',
        whereArgs: <Object?>['d-2'],
      );

      final TotalDelPeriodo mes = await documentos.totalDe(delMes);
      expect(mes.facturas, 1);
      expect(mes.vendido, Colones.de(30000));
      expect((await documentos.serieMensualDe(2026))[7].vendido, Colones.de(30000));
    });
  });

  group('los abonos de una cuenta anulada salen de las consultas', () {
    /// Dos ventas fiadas de agosto, cada una con su cuenta y un abono recibido HOY.
    Future<void> sembrarAbonosDeHoy() async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-08-01', estado: 'FIADA');
      await sembrarCuenta('c-1', 'd-1');
      await sembrarAbono(id: 'a-1', cuentaId: 'c-1', monto: 15000, diaContable: _hoy.texto);
      await sembrarDocumento(
        id: 'd-2',
        numero: 8002,
        diaContable: '2026-08-01',
        estado: EstadoDeFactura.anulada.clave,
      );
      await sembrarCuenta('c-2', 'd-2', estado: 'ANULADA');
      await sembrarAbono(
        id: 'a-2',
        cuentaId: 'c-2',
        monto: 20000,
        diaContable: _hoy.texto,
        forma: FormaDePago.efectivo,
      );
    }

    test('cierreDe · lo recibido del día deja afuera el abono de la cuenta anulada', () async {
      await sembrarAbonosDeHoy();

      expect((await documentos.cierreDe(_hoy)).recibido, Colones.de(15000));
    });

    test('totalDe · lo mismo en el rango', () async {
      await sembrarAbonosDeHoy();

      expect((await documentos.totalDe(Periodo.mes(_hoy))).recibido, Colones.de(15000));
    });

    test('serieMensualDe · lo mismo en el mes', () async {
      await sembrarAbonosDeHoy();

      final List<TotalDelPeriodo> serie = await documentos.serieMensualDe(2026);

      expect(serie[8].recibido, Colones.de(15000));
    });

    test('ingresosPorFormaDe · fuera del desglose, y el criterio de aceptación de la historia en pie', () async {
      await sembrarAbonosDeHoy();
      final Periodo dia = Periodo.dia(_hoy);

      final IngresosPorForma i = await documentos.ingresosPorFormaDe(dia);

      expect(i.total, Colones.de(15000));
      expect(i.total, (await documentos.totalDe(dia)).recibido);
      expect(i.total, (await documentos.cierreDe(_hoy)).recibido);
    });

    test('un día pasado baja: el abono de agosto sale de agosto al anular la cuenta', () async {
      const String agosto = '2026-08-14';
      final DiaContable diaDelAbono = DiaContable.deTexto(agosto);
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-08-01', estado: 'FIADA');
      await sembrarCuenta('c-1', 'd-1');
      await sembrarAbono(id: 'a-1', cuentaId: 'c-1', monto: 20000, diaContable: agosto);
      expect((await documentos.cierreDe(diaDelAbono)).recibido, Colones.de(20000));

      await db.update(
        'cuentas_por_cobrar',
        <String, Object?>{'estado': 'ANULADA'},
        where: 'id = ?',
        whereArgs: <Object?>['c-1'],
      );

      expect((await documentos.cierreDe(diaDelAbono)).recibido, Colones.cero);
      expect((await documentos.totalDe(Periodo.mes(diaDelAbono))).recibido, Colones.cero);
      expect((await documentos.serieMensualDe(2026))[7].recibido, Colones.cero);
    });

    test('los abonos de una cuenta abierta y de una saldada siguen contando', () async {
      await sembrarDocumento(id: 'd-1', numero: 8001, diaContable: '2026-08-01', estado: 'FIADA');
      await sembrarCuenta('c-1', 'd-1');
      await sembrarAbono(id: 'a-1', cuentaId: 'c-1', monto: 15000, diaContable: _hoy.texto);
      await sembrarDocumento(id: 'd-3', numero: 8003, diaContable: '2026-08-01', estado: 'PAGADA');
      await sembrarCuenta('c-3', 'd-3', estado: 'SALDADA');
      await sembrarAbono(id: 'a-3', cuentaId: 'c-3', monto: 10000, diaContable: _hoy.texto);

      expect((await documentos.cierreDe(_hoy)).recibido, Colones.de(25000));
      expect((await documentos.totalDe(Periodo.dia(_hoy))).recibido, Colones.de(25000));
    });
  });
}
