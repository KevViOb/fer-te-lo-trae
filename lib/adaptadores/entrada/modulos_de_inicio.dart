import 'package:flutter/material.dart';

import '../../nucleo/seguridad/accion.dart';

/// Los ocho bloques del inicio, con la acción que exige cada uno.
enum Modulo {
  clientes('Clientes', Icons.group_outlined, Accion.administrarClientes),
  cuentas('Cuentas por cobrar', Icons.account_balance_wallet_outlined,
      Accion.consultarCuentasPorCobrar),
  cierre('Cierre y reportes', Icons.bar_chart, Accion.consultarCierreYReportes),
  bitacora('Bitácora', Icons.history, Accion.consultarBitacora),
  sincronizar('Sincronizar', Icons.sync, Accion.sincronizarDispositivos),
  respaldos('Respaldos', Icons.archive_outlined, Accion.exportarRespaldo),
  cotizar('Cotizar', Icons.request_quote_outlined, Accion.emitirFacturaYCotizacion,
      detalle: 'Nueva cotización',
      consulta: 'Ver cotizaciones',
      accionDeConsulta: Accion.consultarCotizaciones),
  facturar('Facturar', Icons.receipt_long_outlined, Accion.emitirFacturaYCotizacion,
      detalle: 'Nueva factura',
      consulta: 'Ver facturas',
      accionDeConsulta: Accion.consultarFacturas);

  const Modulo(this.nombre, this.icono, this.accion,
      {this.detalle, this.consulta, this.accionDeConsulta});

  final String nombre;
  final IconData icono;
  final Accion accion;
  final String? detalle;

  /// El segundo toque dentro del bloque, si lo tiene, y la acción que exige.
  final String? consulta;
  final Accion? accionDeConsulta;

  String get clave => name;
}
