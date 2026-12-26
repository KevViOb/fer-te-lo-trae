/// Una fila del listado de cotizaciones.
library;

import '../numeracion/numero_de_documento.dart';
import '../valor/colones.dart';
import 'vencimiento.dart';

/// Lo que el listado muestra de una cotización, y nada más.
final class ResumenDeCotizacion {
  const ResumenDeCotizacion({
    required this.id,
    required this.numero,
    required this.fechaHora,
    required this.cliente,
    required this.venceEl,
    required this.total,
  });

  /// Con qué se pide el detalle.
  final String id;

  /// Se presenta con su prefijo.
  final NumeroDeDocumento numero;

  /// Cuándo se entregó.
  final DateTime fechaHora;

  /// El nombre del cliente, o `null` si la cotización se dio al mostrador.
  final String? cliente;

  /// Hasta cuándo vale el precio.
  final Vencimiento venceEl;

  /// El total, leído de su columna.
  final Colones total;

  /// Si a las [momento] la cotización ya perdió su vigencia.
  bool estaVencidaA(DateTime momento) => venceEl.vencidoA(momento);
}
