import '../valor/colones.dart';
import 'forma_de_pago.dart';
import 'pago.dart';

/// SINPE Móvil o transferencia.
final class PagoElectronico extends Pago {
  PagoElectronico({
    required super.id,
    required super.monto,
    required super.fechaHora,
    required this.canal,
    this.referencia,
  });

  final CanalElectronico canal;

  /// El número de comprobante que da SINPE o el banco.
  final String? referencia;

  @override
  FormaDePago get forma => canal.forma;

  @override
  Colones get vuelto => Colones.cero;
}
