import '../valor/colones.dart';
import 'forma_de_pago.dart';
import 'pago.dart';

/// Billetes en la mano.
final class PagoEfectivo extends Pago {
  /// Rechaza que el efectivo entregado sea menor que [monto], y es el H-03 de esta historia.
  PagoEfectivo({
    required super.id,
    required super.monto,
    required super.fechaHora,
    required this.efectivoEntregado,
  }) {
    if (efectivoEntregado.monto < monto.monto) {
      throw PagoInvalido(
        'El efectivo entregado no alcanza: este pago aporta ${monto.presentado} '
        'y se entregaron ${efectivoEntregado.presentado}',
      );
    }
    if (efectivoEntregado.pasaDelTope) {
      throw PagoInvalido(Colones.motivoDelTope);
    }
  }

  /// Lo que el cliente puso en la mano.
  final Colones efectivoEntregado;

  @override
  FormaDePago get forma => FormaDePago.efectivo;

  @override
  Colones get vuelto => efectivoEntregado - monto;
}
