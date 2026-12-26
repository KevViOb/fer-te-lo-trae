/// Con qué y cuánto se pagó una factura.
library;

import '../valor/colones.dart';
import 'forma_de_pago.dart';

/// Se intentó construir un pago que no puede existir.
class PagoInvalido implements Exception {
  const PagoInvalido(this.motivo);

  final String motivo;

  @override
  String toString() => 'PagoInvalido: $motivo';
}

/// Lo que todo pago tiene, haya entrado por donde haya entrado.
abstract class Pago {
  /// Un pago de cero no se construye.
  Pago({
    required this.id,
    required this.monto,
    required this.fechaHora,
  }) {
    if (monto == Colones.cero) {
      throw const PagoInvalido('Un pago tiene que ser de al menos un colón');
    }
    if (monto.pasaDelTope) {
      throw PagoInvalido(Colones.motivoDelTope);
    }
  }

  /// UUID, que entra por parámetro y no se fabrica acá.
  final String id;

  /// Lo que este medio aporta a la factura, no lo que el cliente entregó.
  final Colones monto;

  /// Cuándo se recibió.
  final DateTime fechaHora;

  /// Por dónde entró.
  FormaDePago get forma;

  /// Cuánto hay que devolverle al cliente por este pago.
  Colones get vuelto;
}
