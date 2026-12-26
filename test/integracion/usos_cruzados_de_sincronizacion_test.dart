/// Historias de uso entre equipos.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/pdf/generador_pdf_impreso.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_ventas_sqlite.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';

import 'package:fertelotrae/adaptadores/entrada/textos_de_sincronizacion.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/asientos_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/equipo_presentado.dart';

import 'equipo_sqlite.dart';

final DiaContable _ref = DiaContable.deTexto('2026-12-15');

/// Todo lo que las pantallas y los reportes dicen, como texto comparable.
Future<List<String>> vista(EquipoSqlite e) async {
  final List<String> v = <String>[];
  final Periodo mes = Periodo.mes(_ref);
  for (int d = 1; d <= 20; d++) {
    final DiaContable dia = DiaContable.deTexto('2026-12-${d.toString().padLeft(2, '0')}');
    final c = await e.documentos.cierreDe(dia);
    v.add('cierre ${dia.texto} ${c.facturas} ${c.vendido.monto} ${c.recibido.monto}');
  }
  final t = await e.documentos.totalDe(mes);
  v.add('total ${t.facturas} ${t.vendido.monto} ${t.recibido.monto}');
  for (final s in await e.documentos.serieMensualDe(2026)) {
    v.add('serie ${s.periodo.desde.texto} ${s.facturas} ${s.vendido.monto} ${s.recibido.monto}');
  }
  final formas = await e.documentos.ingresosPorFormaDe(mes);
  for (final FormaDePago f in FormaDePago.values) {
    v.add('forma ${f.clave} ${formas.montoDe(f).monto}');
  }
  for (final a in (await e.documentos.loMasVendidoDe(mes)).articulos) {
    v.add('articulo ${a.descripcion} ${a.cantidad}');
  }
  final conv = await e.documentos.conversionDe(mes);
  v.add('conversion ${conv.entregadas} ${conv.convertidas}');
  for (final r in await e.documentos.facturasDe(mes)) {
    v.add('factura ${r.numero.presentado} ${r.cliente} ${r.estado.clave} ${r.total.monto} '
        '${r.diaContable.texto}');
  }
  for (final r in await e.documentos.cotizacionesDe(mes)) {
    v.add('cotizacion ${r.numero.presentado} ${r.cliente} ${r.total.monto}');
  }
  for (final x in await RegistroDeVentasSqlite(e.db).del(mes)) {
    v.add('hoja ${x.numero.presentado} ${x.codigoDeCliente} ${x.estado.clave} ${x.total.monto} '
        '${x.efectivo?.monto} ${x.sinpe?.monto} ${x.transferencia?.monto} ${x.saldo?.monto} '
        '${x.motivoDeAnulacion}');
  }
  for (final d in await e.cuentas.quienesDeben()) {
    v.add('deudor ${d.codigo.presentado} ${d.nombre} ${d.saldo.monto} ${d.cuentas}');
    for (final c in await e.cuentas.deudaDe(d.clienteId)) {
      v.add('  cuenta ${c.numero.presentado} ${c.montoOriginal.monto} ${c.saldo.monto} '
          '${c.abonos.map((a) => a.monto.monto).join(',')}');
    }
  }
  for (final Cliente c in await e.clientes.buscar('')) {
    v.add('cliente ${c.codigo.presentado} ${c.nombre} ${c.whatsapp}');
  }
  for (final r in await e.documentos.facturasDe(mes)) {
    final Factura f = (await e.documentos.porId(r.id))!;
    final CuentaPorCobrar? k = await e.cuentas.cuentaDeFactura(r.id);
    if (k != null && k.montoOriginal.monto + k.abonado.monto > 0) {
      v.add('detalle ${f.numero.presentado} ${k.montoOriginal.monto} ${k.saldo.monto} '
          '${k.cobradoDeMas.monto} ${k.estado.clave} ${f.anulacion?.montoPorDevolver?.monto}');
    }
    final Cliente? cli = f.clienteId == null ? null : await e.clientes.porId(f.clienteId!);
    final papel = await GeneradorPdfImpreso().generar(
        f,
        cli == null
            ? null
            : ClienteImpreso.de(cli),
        AbonosImpresos.de(f,
            abonos: await e.cuentas.abonosDe(f.id), al: DateTime(2026, 12, 1, 10)));
    v.add('papel ${f.numero.presentado} ${papel.length}');
  }
  v.sort();
  return v;
}

Future<void> iguales(EquipoSqlite a, EquipoSqlite b) async =>
    expect(await vista(b), await vista(a));

Future<(PlanDeFusion, PlanDeFusion)> pasar(EquipoSqlite a, EquipoSqlite b) async {
  final planes = await sincronizar(a, b);
  await iguales(a, b);
  return planes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late EquipoSqlite pc;
  late EquipoSqlite cel;

  Future<void> dos() async {
    pc = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    cel = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela);
  }

  test('tres equipos en cadena, con abonos y correcciones sobre lo recibido', () async {
    await dos();
    final EquipoSqlite tercero = await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    final Factura f = await pc.emitir(precio: 10000, pagado: 2000, cliente: ana.id);
    await pasar(pc, cel);
    await cel.abonar(f.id, 3000);
    await pasar(cel, tercero);
    await tercero.abonar(f.id, 1000);
    await tercero.corregir(f.id, precio: 12000, pagado: 2000, cliente: ana.id);
    await pasar(tercero, pc);
    await pasar(pc, cel);
    await iguales(pc, tercero);
    await pc.abonar(f.id, 1000);
    await pc.anular(f.id);
    await pasar(pc, tercero);
    await pasar(tercero, cel);
    await iguales(pc, cel);
  });

  test('anular una con cobro de más: queda por devolver todo lo abonado', () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    final Factura f = await pc.emitir(precio: 10000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    await pc.abonar(f.id, 8000);
    await cel.abonar(f.id, 7000);
    await pasar(pc, cel);
    expect((await pc.cuentas.cuentaDeFactura(f.id))!.cobradoDeMas.monto, 5000);
    await cel.anular(f.id);
    await pasar(pc, cel);
    expect((await pc.documentos.porId(f.id))!.anulacion!.montoPorDevolver!.monto, 15000);
  });

  test('con cobro de más se puede corregir el texto y sincronizar', () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    final Factura f = await pc.emitir(precio: 10000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    await pc.abonar(f.id, 8000);
    await cel.abonar(f.id, 7000);
    await pasar(pc, cel);
    await cel.corregir(f.id, precio: 10000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
  });

  test('fiada corregida a contado con abonos del otro equipo', () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    final Factura f = await pc.emitir(precio: 10000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    await cel.abonar(f.id, 4000);
    pc.pasan(const Duration(hours: 1));
    await pc.corregir(f.id, precio: 10000);
    await pasar(pc, cel);

    await cel.corregir(f.id, precio: 11000);
    await pasar(pc, cel);
    await pc.anular(f.id);
    await pasar(pc, cel);
  });

  test('la venta de las 22:00 cae en el mismo día en los dos', () async {
    await dos();
    pc.reloj.ahora = DateTime(2026, 12, 3, 22);
    await pc.emitir(precio: 5000);
    cel.reloj.ahora = DateTime(2026, 12, 3, 22);
    await pasar(pc, cel);
    expect((await cel.documentos.cierreDe(DiaContable.deTexto('2026-12-04'))).vendido.monto, 5000);
  });

  test('un equipo recién instalado recibe todo y ve lo mismo', () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    await pc.emitir(precio: 9000, pagado: 1000, cliente: ana.id);
    final Cotizacion c = await pc.cotizar(cliente: ana.id);
    await pc.convertir(c.id);
    await pasar(pc, cel);
  });

  test('el mismo bloque reinstalado sigue sin repetir número', () async {
    await dos();
    final Factura vieja = await pc.emitir(precio: 1000);
    await pasar(pc, cel);
    final EquipoSqlite otraVez =
        await EquipoSqlite.nuevo(EquipoDelNegocio.computadora, nombre: 'pc2');
    await pasar(otraVez, cel);
    final Factura nueva = await otraVez.emitir(precio: 1000);
    expect(nueva.numero.valor, vieja.numero.valor + 1);
  });

  test('corregida a otro cliente con abono del primero: el aviso no le pide devolver a quien no pagó',
      () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    final Cliente beto = await pc.registrarCliente('Beto Solís');
    final Factura f = await pc.emitir(precio: 10000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    await cel.abonar(f.id, 5000);
    pc.pasan(const Duration(hours: 1));
    await pc.corregir(f.id, precio: 3000, pagado: 0, cliente: beto.id);
    final (PlanDeFusion p, _) = await pasar(pc, cel);
    final SeCobroDeMas aviso = p.avisos.whereType<SeCobroDeMas>().single;
    final String texto = textoDeAviso(aviso, <String, ClienteNombrado>{
      ana.id: (codigo: ana.codigo.presentado, nombre: ana.nombre),
      beto.id: (codigo: beto.codigo.presentado, nombre: beto.nombre),
    });
    expect(texto, isNot(contains('a Beto')), reason: 'la plata la puso Ana');
    expect(texto, contains('Ana Mora (${ana.codigo.presentado}) ₡5 000'));
    expect(p.avisos, hasLength(1), reason: 'dos avisos sobre la misma factura se contradicen');
  });

  test('corregida a otro cliente y anulada: la devolución no se le promete a quien no pagó',
      () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    final Cliente beto = await pc.registrarCliente('Beto Solís');
    final Factura f = await pc.emitir(precio: 10000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    await cel.abonar(f.id, 5000);
    pc.pasan(const Duration(hours: 1));
    await pc.corregir(f.id, precio: 10000, pagado: 0, cliente: beto.id);
    await pc.anular(f.id);
    final (PlanDeFusion p, _) = await pasar(pc, cel);
    final String texto = textoDeAviso(
        p.avisos.whereType<VentaQuedoAnulada>().single, <String, ClienteNombrado>{
      ana.id: (codigo: ana.codigo.presentado, nombre: ana.nombre),
      beto.id: (codigo: beto.codigo.presentado, nombre: beto.nombre),
    });
    expect(texto, isNot(contains('devolución a Beto')), reason: 'los 5 000 los puso Ana');
    expect(texto, contains('Pendiente de devolución: Ana Mora (${ana.codigo.presentado}) ₡5 000'));
  });

  test('fiada en cada equipo, la deuda completa en los dos y al volver a fiar', () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    await pasar(pc, cel);
    await pc.emitir(precio: 7000, pagado: 0, cliente: ana.id);
    await cel.emitir(precio: 4000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    expect((await pc.cuentas.saldoDe(ana.id)).monto, 11000);
    expect((await cel.cuentas.saldoDe(ana.id)).monto, 11000);

    await cel.emitir(precio: 1000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    expect((await pc.cuentas.saldoDe(ana.id)).monto, 12000);
  });

  test('un nombre con emoji viaja', () async {
    await dos();
    await pc.registrarCliente('Ana 👟 Mora');
    await pasar(pc, cel);
  });

  test('lo cobrado de más queda anotado en algún lado después de cerrar la pantalla', () async {
    await dos();
    final Cliente ana = await pc.registrarCliente('Ana Mora');
    final Factura f = await pc.emitir(precio: 10000, pagado: 0, cliente: ana.id);
    await pasar(pc, cel);
    await pc.abonar(f.id, 8000);
    await cel.abonar(f.id, 7000);
    final (PlanDeFusion p, _) = await pasar(pc, cel);

    final List<AsientoBitacora> asientos = asientosDeSincronizacion(
      plan: p,
      recibido: cuentaDe(p),
      otro: EquipoPresentado(id: 'x', equipo: 'Celular', bloque: EquipoDelNegocio.celularGabriela.bloque, versionDeLaBase: 20, persona: 'Rafael'),
      idUsuario: 'u',
      momento: pc.reloj.ahora,
      identificadores: pc.ids,
      fechaDe: MarcaDeTiempo.aFechaObligatoria,
    );
    expect(p.avisos.whereType<SeCobroDeMas>(), hasLength(1));
    expect(asientos.map((AsientoBitacora a) => a.detalle).join('\n'), contains('F-'),
        reason: 'cerrada la pantalla, no queda dónde ver cuánto hay que devolver');
  });

  test('reinstalado que vende antes de sincronizar', () async {
    await dos();
    await pc.emitir(precio: 1000);
    await pasar(pc, cel);
    final EquipoSqlite otraVez =
        await EquipoSqlite.nuevo(EquipoDelNegocio.computadora, nombre: 'pc2');
    await otraVez.emitir(precio: 2000);
    final plan = planDe(await otraVez.almacen.foto(), await cel.almacen.foto());
    expect(plan.numerosRepetidos, isNotEmpty);
  });
}
