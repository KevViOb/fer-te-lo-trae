import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/historial_de_cliente_sqlite.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/compras_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

import 'equipo_sqlite.dart';

Future<List<CompraDeCliente>> _compras(EquipoSqlite equipo, Cliente cliente) =>
    HistorialDeClienteSqlite(equipo.db).de(cliente.id);

List<String> _ids(List<CompraDeCliente> compras) =>
    <String>[for (final CompraDeCliente c in compras) c.factura.id];

Future<EquipoSqlite> _rafael() => EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);

void main() {
  setUpAll(sqfliteFfiInit);

  test('todas las suyas, de la más nueva a la más vieja, con fecha, total y estado',
      () async {
    final EquipoSqlite equipo = await _rafael();
    final Cliente ana = await equipo.registrarCliente('Ana Mora');
    final Cliente luis = await equipo.registrarCliente('Luis Rojas');
    final Factura primera = await equipo.emitir(cliente: ana.id, precio: 1000);
    equipo.pasan(const Duration(days: 1));
    await equipo.emitir(cliente: luis.id);
    await equipo.emitir();
    final Factura segunda = await equipo.emitir(cliente: ana.id, precio: 2000, pagado: 500);
    equipo.pasan(const Duration(minutes: 1));
    final Factura tercera = await equipo.emitir(cliente: ana.id, precio: 3000);
    await equipo.cotizar(cliente: ana.id);
    await equipo.anular(tercera.id);

    final List<CompraDeCliente> compras = await _compras(equipo, ana);

    expect(_ids(compras), <String>[tercera.id, segunda.id, primera.id]);
    expect(compras[1].factura.total, Colones.de(2000));
    expect(compras[1].factura.fechaHora, segunda.fechaHora.toUtc());
    expect(compras[1].factura.numero, segunda.numero);
    expect(compras[1].factura.cliente, 'Ana Mora');
    expect(
      <EstadoDeFactura>[for (final CompraDeCliente c in compras) c.factura.estado],
      <EstadoDeFactura>[EstadoDeFactura.anulada, EstadoDeFactura.fiada, EstadoDeFactura.pagada],
    );
    expect(<Colones>[for (final CompraDeCliente c in compras) c.debe],
        <Colones>[Colones.cero, Colones.de(1500), Colones.cero]);
  });

  test('las cifras de arriba, y lo que debe es lo que dice «Quién me debe»', () async {
    final EquipoSqlite uno = await _rafael();
    final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    final Cliente ana = await uno.registrarCliente('Ana Mora');
    final Cliente luis = await uno.registrarCliente('Luis Rojas');
    await uno.emitir(cliente: ana.id, precio: 1000);
    await uno.emitir(cliente: ana.id, precio: 4000, pagado: 1000);
    final Factura saldada = await uno.emitir(cliente: ana.id, precio: 2000, pagado: 500);
    await uno.abonar(saldada.id, 1500);
    final Factura anulada = await uno.emitir(cliente: ana.id, precio: 9000, pagado: 100);
    await uno.anular(anulada.id);
    final Factura deMas = await uno.emitir(cliente: ana.id, precio: 5000, pagado: 0);
    await uno.emitir(cliente: luis.id, precio: 700, pagado: 0);
    await sincronizar(uno, otro);
    await uno.abonar(deMas.id, 5000);
    await otro.abonar(deMas.id, 3000);
    await sincronizar(uno, otro);
    expect((await uno.cuentas.cuentaDeFactura(deMas.id))!.cobradoDeMas, Colones.de(3000));

    final TotalesDeCompras totales = TotalesDeCompras.de(await _compras(uno, ana));

    expect(totales.cuantas, 4);
    expect(totales.comprado, Colones.de(12000));
    expect(totales.debe, Colones.de(3000));
    final DeudaDeCliente enQuienMeDebe = (await uno.cuentas.quienesDeben())
        .singleWhere((DeudaDeCliente d) => d.clienteId == ana.id);
    expect(totales.debe, enQuienMeDebe.saldo);
  });

  test('solo anuladas, se ven y suman cero', () async {
    final EquipoSqlite equipo = await _rafael();
    final Cliente ana = await equipo.registrarCliente('Ana Mora');
    final Factura una = await equipo.emitir(cliente: ana.id, pagado: 0);
    await equipo.anular(una.id);

    final List<CompraDeCliente> compras = await _compras(equipo, ana);
    final TotalesDeCompras totales = TotalesDeCompras.de(compras);

    expect(_ids(compras), <String>[una.id]);
    expect(totales.cuantas, 0);
    expect(totales.comprado, Colones.cero);
    expect(totales.debe, Colones.cero);
  });

  test('corregida a otro cliente, pasa al nuevo', () async {
    final EquipoSqlite equipo = await _rafael();
    final Cliente ana = await equipo.registrarCliente('Ana Mora');
    final Cliente luis = await equipo.registrarCliente('Luis Rojas');
    final Factura una = await equipo.emitir(cliente: ana.id, precio: 4000, pagado: 0);

    await equipo.corregir(una.id, precio: 4000, pagado: 0, cliente: luis.id);

    expect(await _compras(equipo, ana), isEmpty);
    expect(_ids(await _compras(equipo, luis)), <String>[una.id]);
  });

  test('aunque el anterior haya abonado en otro equipo, y la deuda pasa con ella', () async {
    final EquipoSqlite uno = await _rafael();
    final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    final Cliente ana = await uno.registrarCliente('Ana Mora');
    final Cliente luis = await uno.registrarCliente('Luis Rojas');
    final Factura una = await uno.emitir(cliente: ana.id, precio: 4000, pagado: 0);
    await sincronizar(uno, otro);
    await uno.abonar(una.id, 1000);
    await otro.corregir(una.id, precio: 4000, pagado: 0, cliente: luis.id);

    await sincronizar(uno, otro);

    expect(await _compras(uno, ana), isEmpty);
    expect((await _compras(uno, luis)).single.debe, Colones.de(3000));
  });

  test('una venta que llegó de otro equipo aparece igual', () async {
    final EquipoSqlite uno = await _rafael();
    final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    final Cliente ana = await uno.registrarCliente('Ana Mora');
    await sincronizar(uno, otro);
    final Factura alla = await otro.emitir(cliente: ana.id, precio: 2500, pagado: 500);

    await sincronizar(uno, otro);

    final CompraDeCliente llegada = (await _compras(uno, ana)).single;
    expect(llegada.factura.id, alla.id);
    expect(llegada.debe, Colones.de(2000));
  });

  test('500 facturas de un cliente entre 5000, en menos de dos segundos', () async {
    final Directory carpeta = await Directory.systemTemp.createTemp('historial');
    final Database db = await EquipoSqlite.abrir('${carpeta.path}${Platform.pathSeparator}h.db');
    addTearDown(() async {
      await db.close();
      await carpeta.delete(recursive: true);
    });
    await db.execute('PRAGMA foreign_keys = OFF');
    final Batch lote = db.batch();
    for (int i = 1; i <= 5000; i++) {
      lote.insert('documentos', <String, Object?>{
        'id': 'd$i',
        'tipo': Factura.claveDeTipo,
        'serie': SerieDeNumeracion.facturas.clave,
        'numero': i,
        'fecha_hora': i * 60000,
        'dia_contable': '2026-12-01',
        'cliente_id': i % 10 == 0 ? 'ana' : 'c${i % 97}',
        'usuario_id': 'u',
        'dispositivo_id': 'e',
        'estado': EstadoDeFactura.fiada.clave,
        'subtotal': 1000,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': 1000,
      });
      lote.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'x$i',
        'documento_id': 'd$i',
        'cliente_id': i % 10 == 0 ? 'ana' : 'c${i % 97}',
        'monto_original': 1000,
        'saldo': 1000,
        'cobrado_de_mas': 0,
        'estado': 'ABIERTA',
      });
    }
    await lote.commit(noResult: true);

    final Stopwatch reloj = Stopwatch()..start();
    final List<CompraDeCliente> compras = await HistorialDeClienteSqlite(db).de('ana');
    final TotalesDeCompras totales = TotalesDeCompras.de(compras);
    reloj.stop();

    expect(compras, hasLength(500));
    expect(totales.debe, Colones.de(500000));
    // ignore: avoid_print
    print('${reloj.elapsedMicroseconds / 1000} ms');
    expect(reloj.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
