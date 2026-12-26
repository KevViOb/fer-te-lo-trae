import '../valor/colones.dart';
import 'dia_contable.dart';

/// Cómo cerró un día del negocio.
final class CierreCaja {
  const CierreCaja({
    required this.dia,
    required this.facturas,
    required this.vendido,
    required this.recibido,
  });

  /// El cierre de un día en el que no pasó nada.
  CierreCaja.enCero(this.dia)
      : facturas = 0,
        vendido = Colones.cero,
        recibido = Colones.cero;

  /// El día del negocio, con el corte de las 22:00 ya aplicado.
  final DiaContable dia;

  /// Cuántas facturas del día, no cuáles.
  final int facturas;

  /// La suma de los totales de esas facturas.
  final Colones vendido;

  /// El dinero que entró ese día.
  final Colones recibido;
}
