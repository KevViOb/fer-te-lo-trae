import '../valor/colones.dart';
import 'periodo.dart';

/// Cuánto se vendió y cuánto entró en un período.
final class TotalDelPeriodo {
  const TotalDelPeriodo({
    required this.periodo,
    required this.facturas,
    required this.vendido,
    required this.recibido,
  });

  /// Un período en el que no pasó nada.
  const TotalDelPeriodo.enCero(this.periodo)
      : facturas = 0,
        vendido = Colones.cero,
        recibido = Colones.cero;

  /// El rango que estos números resumen, con su granularidad.
  final Periodo periodo;

  /// Cuántas facturas del período, no cuáles.
  final int facturas;

  /// La suma de los totales de esas facturas.
  final Colones vendido;

  /// El dinero que entró en el período.
  final Colones recibido;
}
