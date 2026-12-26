import '../valor/colones.dart';
import 'pago.dart';

/// La cuenta de un conjunto de pagos, en un solo lugar.
extension SumaDePagos on Iterable<Pago> {
  /// Lo que estos pagos aportan a la factura.
  Colones get montoPagado => fold(
        Colones.cero,
        (Colones acumulado, Pago pago) => acumulado + pago.monto,
      );

  /// Lo que hay que devolverle al cliente.
  Colones get vuelto => fold(
        Colones.cero,
        (Colones acumulado, Pago pago) => acumulado + pago.vuelto,
      );
}
