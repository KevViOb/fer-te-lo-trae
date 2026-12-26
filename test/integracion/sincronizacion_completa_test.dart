import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';

import 'dos_equipos_por_la_red.dart';
import 'equipo_sqlite.dart';

final Periodo _elAnio = Periodo.anio(DiaContable.delCalendario(DateTime(2026, 12, 1)));

String _pago(Pago p) => '${p.id} ${p.forma.name} ${p.monto.monto} ${p.fechaHora.toUtc()}';

String _lineas(List<LineaDocumento> lineas) => <String>[
      for (final LineaDocumento l in lineas)
        '${l.descripcion} x${l.cantidad} ${l.subtotal.monto}',
    ].join(', ');

/// Lo que ve quien usa la aplicación, una línea por dato.
Future<List<String>> _loQueSeVe(EquipoSqlite e) async {
  final List<String> ve = <String>[];

  for (DateTime d = DateTime(2026, 11, 30);
      d.isBefore(DateTime(2027));
      d = DateTime(d.year, d.month, d.day + 1)) {
    final CierreCaja c = await e.documentos.cierreDe(DiaContable.delCalendario(d));
    if (c.facturas != 0 || c.vendido.monto != 0 || c.recibido.monto != 0) {
      ve.add('cierre ${c.dia.texto}: ${c.facturas} ${c.vendido.monto} ${c.recibido.monto}');
    }
  }

  for (final ResumenDeFactura r in await e.documentos.facturasDe(_elAnio)) {
    final Factura f = (await e.documentos.porId(r.id))!;
    final CuentaPorCobrar? cuenta = await e.cuentas.cuentaDeFactura(r.id);
    ve.add('factura ${f.numero} ${f.id} ${f.fechaHora.toUtc()} ${r.cliente} ${f.clienteId} '
        '${f.estado.name} ${f.total.monto} [${_lineas(f.lineas)}] '
        '[${f.pagos.map(_pago).join(', ')}] origen ${f.cotizacionOrigenId} '
        'anulada ${f.anulacion?.fechaHora.toUtc()} corregida ${f.corregidaEn?.toUtc()} '
        'cuenta ${cuenta?.clienteId} ${cuenta?.montoOriginal.monto} ${cuenta?.saldo.monto} '
        '${cuenta?.cobradoDeMas.monto} ${cuenta?.estado.name}');
  }

  for (final ResumenDeCotizacion r in await e.documentos.cotizacionesDe(_elAnio)) {
    final Cotizacion c = (await e.documentos.cotizacionPorId(r.id))!;
    final List<String> vendidas = <String>[
      for (final Factura f in await e.documentos.facturasDeCotizacion(r.id)) '${f.numero}',
    ]..sort();
    ve.add('cotizacion ${c.numero} ${c.id} ${r.cliente} ${c.estado.name} ${c.total.monto} '
        '[${_lineas(c.lineas)}] vendida en $vendidas');
  }

  for (final Cliente c in await e.clientes.todos()) {
    ve.add('cliente ${c.codigo.presentado} ${c.id} ${c.nombre} ${c.whatsapp} ${c.correo} '
        '${c.creadoEn.toUtc()} ${c.modificadoEn?.toUtc()} debe ${(await e.cuentas.saldoDe(c.id)).monto}');
    for (final CuentaDeLaDeuda d in await e.cuentas.deudaDe(c.id)) {
      final List<String> abonos = <String>[
        for (final Abono a in d.abonos) _pago(a.pago),
      ]..sort();
      ve.add('cuenta de ${c.id}: ${d.numero} ${d.montoOriginal.monto} ${d.saldo.monto} $abonos');
    }
  }

  for (final DeudaDeCliente d in await e.cuentas.quienesDeben()) {
    ve.add('deudor ${d.clienteId} ${d.nombre} ${d.saldo.monto} en ${d.cuentas}');
  }
  return ve..sort();
}

Future<(SincronizacionCompleta, SincronizacionCompleta)> _pasarse(
    EquipoSqlite pc, EquipoSqlite celular) async {
  final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
      await sincronizarPorLaRed(pc, celular);
  expect(a, isA<SincronizacionCompleta>());
  expect(b, isA<SincronizacionCompleta>());
  return (a as SincronizacionCompleta, b as SincronizacionCompleta);
}

/// Lo que hace cada equipo por su lado.
Future<
    ({
      Cliente cliente,
      Factura fiada,
      Factura aCorregir,
      Factura aAnular,
      Cotizacion vigente,
    })> _trabajar(EquipoSqlite e, String nombre) async {
  final Cliente cliente = await e.registrarCliente(nombre, whatsapp: null);
  await e.emitir(precio: 8000);
  final Factura fiada = await e.emitir(precio: 20000, pagado: 5000, cliente: cliente.id);
  e.pasan(const Duration(days: 1));
  await e.abonar(fiada.id, 3000);
  final Factura aCorregir = await e.emitir(precio: 12000, cliente: cliente.id);
  await e.corregir(aCorregir.id, precio: 9000, pagado: 4000, cliente: cliente.id);
  final Factura aAnular = await e.emitir(precio: 7000, pagado: 1000, cliente: cliente.id);
  await e.anular(aAnular.id);
  final Cotizacion aVender = await e.cotizar(precio: 15000, cliente: cliente.id);
  await e.convertir(aVender.id);
  final Cotizacion vigente = await e.cotizar(precio: 6000);
  e.pasan(const Duration(days: 1));
  return (
    cliente: cliente,
    fiada: fiada,
    aCorregir: aCorregir,
    aAnular: aAnular,
    vigente: vigente,
  );
}

void main() {
  test('dos equipos trabajan por separado, se sincronizan y ven lo mismo', () async {
    final Directory carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');

    addTearDown(() => carpeta.delete(recursive: true));
    final EquipoSqlite pc = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora,
        ruta: '${carpeta.path}/pc.db');
    final EquipoSqlite celular = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela,
        ruta: '${carpeta.path}/celular.db');

    final enPc = await _trabajar(pc, 'Ana Mora');
    final enCelular = await _trabajar(celular, 'Beto Solís');

    await pc.db.insert('ingreso', <String, Object?>{
      'unico': 1,
      'ultimo_usuario_id': 'propietario',
      'con_equipo_id': 'propietario',
      'contrasena_en': 1,
    });

    final (SincronizacionCompleta a, SincronizacionCompleta b) = await _pasarse(pc, celular);
    expect(a.recibido, b.enviado);
    expect(b.recibido, a.enviado);
    expect(a.recibido.ventas, 5);
    expect(a.recibido.cotizaciones, 2);
    expect(a.recibido.clientes, 1);
    expect(a.conflictos, isEmpty);
    final List<String> ve = await _loQueSeVe(pc);
    expect(await _loQueSeVe(celular), ve);
    expect(ve.where((String l) => l.startsWith('factura ')), hasLength(10));
    expect(ve.where((String l) => l.startsWith('cotizacion ')), hasLength(4));
    expect(ve.where((String l) => l.startsWith('cliente ')), hasLength(2));
    expect(ve.where((String l) => l.startsWith('deudor ')), hasLength(2));
    expect(ve.where((String l) => l.startsWith('cierre ')), isNotEmpty);

    expect(await celular.db.query('ingreso'), isEmpty);
    expect((await pc.db.query('ingreso')).single['con_equipo_id'], 'propietario');

    final (SincronizacionCompleta a2, SincronizacionCompleta b2) = await _pasarse(pc, celular);
    for (final SincronizacionCompleta fin in <SincronizacionCompleta>[a2, b2]) {
      expect(fin.recibido, const CuentaDeRegistros());
      expect(fin.enviado, const CuentaDeRegistros());
      expect(fin.conflictos, isEmpty);
    }
    expect(await _loQueSeVe(pc), ve);
    expect(await _loQueSeVe(celular), ve);

    final Factura sigueEnPc = await pc.emitir(precio: 1000);
    final Factura sigueEnCelular = await celular.emitir(precio: 1000);
    expect(sigueEnPc.numero.serie, enPc.fiada.numero.serie);
    expect(sigueEnCelular.numero.serie, enCelular.fiada.numero.serie);

    expect(sigueEnPc.numero.valor, enPc.fiada.numero.valor + 4);
    expect(sigueEnCelular.numero.valor, enCelular.fiada.numero.valor + 4);

    pc.pasan(const Duration(days: 1));
    celular.pasan(const Duration(days: 1));
    await pc.abonar(enPc.fiada.id, 12000);
    await celular.abonar(enPc.fiada.id, 10000);
    await pc.anular(enCelular.fiada.id);
    celular.pasan(const Duration(hours: 1));
    await celular.corregir(enCelular.fiada.id,
        precio: 25000, pagado: 5000, cliente: enCelular.cliente.id);
    await pc.convertir(enPc.vigente.id);
    await celular.convertir(enPc.vigente.id);
    await pc.editarCliente(enPc.cliente.id, 'Ana Mora Vega');
    celular.pasan(const Duration(hours: 1));
    await celular.editarCliente(enPc.cliente.id, 'Ana Mora Ruiz');

    final (SincronizacionCompleta a3, SincronizacionCompleta b3) = await _pasarse(pc, celular);
    for (final SincronizacionCompleta fin in <SincronizacionCompleta>[a3, b3]) {
      expect(fin.avisos.whereType<SeCobroDeMas>(), hasLength(1));
      expect(fin.avisos.whereType<VentaQuedoAnulada>(), hasLength(1));
      expect(fin.avisos.whereType<CotizacionVendidaDeMas>(), hasLength(1));
      expect(fin.conflictos, isNotEmpty);
    }
    final List<String> despues = await _loQueSeVe(pc);
    expect(await _loQueSeVe(celular), despues);
    expect((await pc.documentos.porId(enCelular.fiada.id))!.estado, EstadoDeFactura.anulada);
    expect((await celular.documentos.porId(enCelular.fiada.id))!.estado, EstadoDeFactura.anulada);

    final CuentaPorCobrar cuenta = (await celular.cuentas.cuentaDeFactura(enPc.fiada.id))!;
    expect(cuenta.saldo.monto, 0);
    expect(cuenta.cobradoDeMas.monto, 10000);
    expect((await pc.clientes.porId(enPc.cliente.id))!.nombre, 'Ana Mora Ruiz');

    final (SincronizacionCompleta a4, _) = await _pasarse(pc, celular);
    expect(a4.recibido, const CuentaDeRegistros());
    expect(a4.enviado, const CuentaDeRegistros());
    expect(a4.conflictos, isEmpty);
    expect(await _loQueSeVe(pc), despues);

    final Factura otraEnPc = await pc.emitir(precio: 1000);
    final Factura otraEnCelular = await celular.emitir(precio: 1000);

    expect(otraEnPc.numero.valor, sigueEnPc.numero.valor + 2);
    expect(otraEnCelular.numero.valor, sigueEnCelular.numero.valor + 2);
  }, timeout: const Timeout(Duration(seconds: 100)));
}
