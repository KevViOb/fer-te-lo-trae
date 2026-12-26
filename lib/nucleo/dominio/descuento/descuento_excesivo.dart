/// Los descuentos que se pasaron del umbral, en los dos niveles.
library;

import '../linea/linea_documento.dart';
import '../linea/suma_de_lineas.dart';
import '../valor/colones.dart';
import 'descuento.dart';

/// Un descuento que se pasó del umbral, con todo lo que la alerta necesita decir.
final class DescuentoExcesivo {
  const DescuentoExcesivo({
    required this.ordenDeLinea,
    required this.sobre,
    required this.base,
    required this.monto,
  });

  /// Cómo se nombra el descuento del documento entero.
  static const String elTotal = 'el total de la venta';

  /// El orden de la línea rebajada, o nulo si el descuento es el del documento.
  final int? ordenDeLinea;

  /// Cómo se nombra en la alerta.
  final String sobre;

  /// Sobre qué se calculó.
  final Colones base;

  /// Cuánto se rebaja, ya topado.
  final Colones monto;

  @override
  bool operator ==(Object other) =>
      other is DescuentoExcesivo &&
      other.ordenDeLinea == ordenDeLinea &&
      other.sobre == sobre &&
      other.base == base &&
      other.monto == monto;

  @override
  int get hashCode => Object.hash(ordenDeLinea, sobre, base, monto);

  @override
  String toString() => '$sobre: ${monto.presentado} sobre ${base.presentado}';
}

/// Los descuentos excesivos de un documento o de un borrador, recorriendo los dos niveles.
List<DescuentoExcesivo> descuentosExcesivosDe({
  required Iterable<LineaDocumento> lineas,
  required Descuento descuentoTotal,
}) {
  final List<DescuentoExcesivo> excesos = <DescuentoExcesivo>[];

  for (final LineaDocumento linea in lineas) {
    if (linea.superaUmbralDescuento) {
      excesos.add(
        DescuentoExcesivo(
          ordenDeLinea: linea.orden,
          sobre: linea.lineaImpresa(),
          base: linea.precioBruto,
          monto: linea.montoDescuento,
        ),
      );
    }
  }

  final Colones subtotal = lineas.subtotal;
  if (descuentoTotal.superaUmbralSobre(subtotal)) {
    excesos.add(
      DescuentoExcesivo(
        ordenDeLinea: null,
        sobre: DescuentoExcesivo.elTotal,
        base: subtotal,
        monto: descuentoTotal.montoSobre(subtotal),
      ),
    );
  }

  return List<DescuentoExcesivo>.unmodifiable(excesos);
}
