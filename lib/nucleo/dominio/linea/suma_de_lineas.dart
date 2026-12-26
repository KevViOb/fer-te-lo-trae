import '../valor/colones.dart';
import 'linea_documento.dart';

/// La cuenta de un conjunto de líneas, en un solo lugar.
extension SumaDeLineas on Iterable<LineaDocumento> {
  /// La suma de los subtotales, que ya llevan aplicado el descuento de cada línea.
  Colones get subtotal => fold(
        Colones.cero,
        (Colones acumulado, LineaDocumento linea) => acumulado + linea.subtotal,
      );

  /// Si entran juntas en un documento sin pasar de [Colones.tope].
  bool get cabenEnUnDocumento => !fold(
        Colones.cero,
        (Colones acumulado, LineaDocumento linea) => acumulado + linea.precioBruto,
      ).pasaDelTope;
}
