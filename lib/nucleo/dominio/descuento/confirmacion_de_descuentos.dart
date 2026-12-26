/// La confirmación de que un descuento excesivo era a propósito.
library;

import 'descuento_excesivo.dart';

final class ConfirmacionDeDescuentos {
  ConfirmacionDeDescuentos(List<DescuentoExcesivo> confirmados)
      : confirmados = List<DescuentoExcesivo>.unmodifiable(confirmados);

  /// Los excesos que se le mostraron a quien confirmó.
  final List<DescuentoExcesivo> confirmados;

  /// Si esta confirmación cubre exactamente [excesos].
  bool cubre(List<DescuentoExcesivo> excesos) {
    if (excesos.length != confirmados.length) {
      return false;
    }
    for (int i = 0; i < excesos.length; i++) {
      if (excesos[i] != confirmados[i]) {
        return false;
      }
    }
    return true;
  }
}
