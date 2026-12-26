/// Lo que el documento entregado al cliente muestra.
library;

import '../descuento/descuento.dart';
import '../linea/linea_documento.dart';
import 'documento.dart';

/// Una línea del cuadro, tal como se imprime.
final class RenglonImpreso {
  const RenglonImpreso._({
    required this.detalle,
    required this.cantidad,
    required this.precio,
    required this.descuento,
    required this.importe,
  });

  final String detalle;

  final String cantidad;

  /// El precio unitario, no el bruto de la línea.
  final String precio;

  /// La rebaja de esta línea, o vacío si no lleva.
  final String descuento;

  /// El subtotal, ya neto.
  final String importe;
}

/// Un renglón del bloque de totales.
final class RenglonDeTotal {
  const RenglonDeTotal._({required this.etiqueta, required this.importe});

  final String etiqueta;

  /// El importe con su signo, si lo lleva.
  final String importe;
}

/// El documento, tal como el cliente lo lee.
final class DesgloseImpreso {
  /// Privado, y no por gusto.
  const DesgloseImpreso._({
    required this.renglones,
    required this.conColumnaDeDescuento,
    required this.subtotal,
    required this.descuentoDelTotal,
    required this.total,
  });

  factory DesgloseImpreso.de(Documento documento) {
    final List<RenglonImpreso> renglones = <RenglonImpreso>[
      for (final LineaDocumento linea in documento.lineas)
        RenglonImpreso._(
          detalle: linea.lineaImpresa(),
          cantidad: '${linea.cantidad}',
          precio: linea.precioUnitario.presentado,
          descuento: linea.descuento is SinDescuento
              ? ''
              : linea.montoDescuento.presentado,
          importe: linea.subtotal.presentado,
        ),
    ];

    return DesgloseImpreso._(
      renglones: List<RenglonImpreso>.unmodifiable(renglones),

      conColumnaDeDescuento: documento.lineas.any(
        (LineaDocumento linea) => linea.descuento is! SinDescuento,
      ),
      subtotal: documento.subtotal.presentado,
      descuentoDelTotal: documento.descuentoTotal is SinDescuento
          ? null
          : RenglonDeTotal._(
              etiqueta: _conMayuscula(documento.descuentoTotal.toString()),
              importe: '−${documento.montoDescuentoTotal.presentado}',
            ),
      total: documento.total.presentado,
    );
  }

  /// Las líneas del cuadro, en el orden del documento.
  final List<RenglonImpreso> renglones;

  /// Si el cuadro lleva columna de descuento.
  final bool conColumnaDeDescuento;

  final String subtotal;

  /// El renglón de la rebaja general, o nulo si no hay.
  final RenglonDeTotal? descuentoDelTotal;

  final String total;

  static String _conMayuscula(String texto) =>
      texto.isEmpty ? texto : texto[0].toUpperCase() + texto.substring(1);
}
