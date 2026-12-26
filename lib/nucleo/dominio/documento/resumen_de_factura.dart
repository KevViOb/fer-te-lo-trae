/// Una fila del listado de facturas.
library;

import '../caja/dia_contable.dart';
import '../numeracion/numero_de_documento.dart';
import '../valor/colones.dart';
import 'estado_de_factura.dart';

/// Lo que el listado muestra de una factura, y nada más.
final class ResumenDeFactura {
  const ResumenDeFactura({
    required this.id,
    required this.numero,
    required this.fechaHora,
    required this.diaContable,
    required this.cliente,
    required this.estado,
    required this.total,
  });

  /// Con qué se pide el detalle.
  final String id;

  /// Se presenta con prefijo —`F-0001`— y se guarda sin él.
  final NumeroDeDocumento numero;

  /// El instante de la emisión.
  final DateTime fechaHora;

  /// El día al que la venta pertenece, que es por el que se filtró.
  final DiaContable diaContable;

  /// El nombre del cliente, no su identificador.
  final String? cliente;

  final EstadoDeFactura estado;

  /// El guardado, no el recalculado.
  final Colones total;
}
