import '../valor/colones.dart';

/// La confirmación de que quien anula vio lo abonado que queda por devolver.
final class ConfirmacionDeDevolucion {
  const ConfirmacionDeDevolucion(this.abonadoConfirmado);

  /// Lo abonado que se le mostró a quien anula.
  final Colones abonadoConfirmado;

  /// Si esta confirmación cubre exactamente [abonadoVigente].
  bool cubre(Colones abonadoVigente) => abonadoVigente == abonadoConfirmado;
}
