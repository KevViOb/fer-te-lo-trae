import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/pdf/generador_pdf_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

import 'equipo_sqlite.dart';
import 'lector_de_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  Future<Uint8List> papel(EquipoSqlite equipo, String facturaId, {String? abonoId}) async =>
      (await ProducirPapelDeFactura(
        pdf: GeneradorPdfImpreso(),
        clientes: equipo.clientes,
        cuentas: equipo.cuentas,
        reloj: equipo.reloj,
      ).de((await equipo.documentos.porId(facturaId))!, abonoId: abonoId))
          .pdf;

  test('al vender, tras un abono y al terminar de pagar', () async {
    final EquipoSqlite equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.values.first);
    final Cliente ana = await equipo.registrarCliente('Ana');
    final Factura factura = await equipo.emitir(
        precio: 22000, pagado: 15000, cliente: ana.id, forma: FormaDePago.sinpe);

    await equipo.emitir(precio: 90000, pagado: 1234, cliente: ana.id);

    final Uint8List alVender = await papel(equipo, factura.id);
    expect(dice(alVender, 'Total ₡22 000'), isTrue);
    expect(dice(alVender, '01/12/2026 SINPE Móvil ₡15 000 Total abonado ₡15 000'), isTrue);
    expect(dice(alVender, 'SALDO PENDIENTE ₡7 000'), isTrue);
    expect(dice(alVender, '₡1 234'), isFalse);
    expect(dice(alVender, 'Al 01/12/2026 10:00'), isTrue);

    equipo.pasan(const Duration(days: 4));
    await equipo.abonar(factura.id, 3000, forma: FormaDePago.efectivo);
    final Uint8List trasAbonar = await papel(equipo, factura.id);
    expect(dice(trasAbonar, 'Abonos anteriores'), isTrue);
    expect(dice(trasAbonar, '01/12/2026 SINPE Móvil ₡15 000'), isTrue);
    expect(dice(trasAbonar, 'ESTE ABONO ₡3 000'), isTrue);
    expect(dice(trasAbonar, 'Abono 2 · 05/12/2026 · Efectivo Total abonado ₡18 000'), isTrue);
    expect(dice(trasAbonar, 'SALDO PENDIENTE ₡4 000'), isTrue);
    expect(dice(trasAbonar, 'Al 05/12/2026 10:00'), isTrue);

    await equipo.abonar(factura.id, 4000);
    final Uint8List pagada = await papel(equipo, factura.id);
    expect(dice(pagada, 'ESTE ABONO ₡4 000'), isTrue);
    expect(dice(pagada, 'Abono 3 · 05/12/2026 · SINPE Móvil'), isTrue);
    expect(dice(pagada, 'Total abonado ₡22 000'), isTrue);
    expect(dice(pagada, 'Cancelada, sin saldo pendiente'), isTrue);
  });

  test('de contado no dice nada de abonos, y anulada tampoco', () async {
    final EquipoSqlite equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.values.first);
    final Cliente ana = await equipo.registrarCliente('Ana');
    final Factura contado = await equipo.emitir(cliente: ana.id);
    final Factura fiada = await equipo.emitir(pagado: 2000, cliente: ana.id);
    await equipo.abonar(fiada.id, 1000);
    await equipo.anular(fiada.id);

    for (final Factura una in <Factura>[contado, fiada]) {
      final Uint8List pdf = await papel(equipo, una.id);
      expect(dice(pdf, 'bono'), isFalse);
      expect(dice(pdf, 'SALDO'), isFalse);
    }
  });

  test('corregida, el saldo sale del total nuevo', () async {
    final EquipoSqlite equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.values.first);
    final Cliente ana = await equipo.registrarCliente('Ana');
    final Factura factura = await equipo.emitir(precio: 22000, pagado: 15000, cliente: ana.id);
    equipo.pasan(const Duration(hours: 1));
    await equipo.corregir(factura.id, precio: 30000, pagado: 15000, cliente: ana.id);
    await equipo.abonar(factura.id, 5000);

    final Uint8List pdf = await papel(equipo, factura.id);
    expect(dice(pdf, 'Total ₡30 000'), isTrue);
    expect(dice(pdf, 'Total abonado ₡20 000'), isTrue);
    expect(dice(pdf, 'SALDO PENDIENTE ₡10 000'), isTrue);
  });

  test('dos equipos cobran la misma deuda: tras sincronizar, los dos papeles dicen lo mismo',
      () async {
    final EquipoSqlite uno = await EquipoSqlite.nuevo(EquipoDelNegocio.values[0]);
    final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.values[1]);
    final Cliente ana = await uno.registrarCliente('Ana');
    final Factura factura = await uno.emitir(precio: 22000, pagado: 15000, cliente: ana.id);
    await sincronizar(uno, otro);
    await uno.abonar(factura.id, 7000);
    otro.pasan(const Duration(hours: 1));
    await otro.abonar(factura.id, 5000);
    await sincronizar(uno, otro);

    for (final EquipoSqlite equipo in <EquipoSqlite>[uno, otro]) {
      final Uint8List pdf = await papel(equipo, factura.id);
      expect(dice(pdf, 'Total abonado ₡27 000 Pagado de más ₡5 000'), isTrue);
      expect(dice(pdf, 'Cancelada, sin saldo pendiente'), isTrue);
    }
  });

  test('con un abono de otro equipo más adelantado, el papel es el del que se registró',
      () async {
    final EquipoSqlite uno = await EquipoSqlite.nuevo(EquipoDelNegocio.values[0]);
    final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.values[1]);
    final Cliente ana = await uno.registrarCliente('Ana');
    final Factura factura = await uno.emitir(precio: 22000, pagado: 0, cliente: ana.id);
    await sincronizar(uno, otro);
    otro.pasan(const Duration(days: 2));
    await otro.abonar(factura.id, 5000);
    await sincronizar(uno, otro);
    await uno.abonar(factura.id, 7000, forma: FormaDePago.efectivo);
    final String mio =
        (await uno.cuentas.abonosDe(factura.id)).firstWhere((Abono a) => a.monto == Colones.de(7000)).id;

    final Uint8List pdf = await papel(uno, factura.id, abonoId: mio);
    expect(dice(pdf, 'Otros abonos'), isTrue);
    expect(dice(pdf, '03/12/2026 SINPE Móvil ₡5 000'), isTrue);
    expect(dice(pdf, 'ESTE ABONO ₡7 000'), isTrue);
    expect(dice(pdf, 'Abono 1 · 01/12/2026 · Efectivo'), isTrue);
    expect(dice(pdf, 'SALDO PENDIENTE ₡10 000'), isTrue);
  });
}
