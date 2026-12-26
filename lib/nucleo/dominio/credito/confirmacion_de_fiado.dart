import '../valor/colones.dart';

/// La confirmación de que fiarle a alguien que ya debe era a propósito.
final class ConfirmacionDeFiado {
  const ConfirmacionDeFiado(this.saldoConfirmado);

  /// El saldo que se le mostró a quien confirmó.
  final Colones saldoConfirmado;

  /// Si esta confirmación cubre exactamente [saldoVigente].
  bool cubre(Colones saldoVigente) => saldoVigente == saldoConfirmado;
}
