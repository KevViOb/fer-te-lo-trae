/// Hasta cuándo vale el precio de una cotización.
library;

/// Se intentó fijar un vencimiento que ya pasó.
class VencimientoEnElPasado implements Exception {
  const VencimientoEnElPasado(this.motivo);

  /// Lleva la fecha adentro, por lo mismo que `SinNumerosDisponibles` lleva su tramo.
  final String motivo;

  @override
  String toString() => 'VencimientoEnElPasado: $motivo';
}

/// El instante hasta el que una cotización mantiene su precio.
final class Vencimiento {
  const Vencimiento._(this.cuando);

  /// Lo que se propone si el usuario no cambia nada.
  static const int diasPorOmision = 3;

  /// El instante en que el precio deja de valer.
  final DateTime cuando;

  /// Los tres días que se le proponen al usuario, contados desde [desde].
  factory Vencimiento.porOmision(DateTime desde) =>
      Vencimiento._(desde.add(const Duration(days: diasPorOmision)));

  /// El vencimiento que el usuario eligió, validado contra [desde].
  factory Vencimiento.el(DateTime cuando, {required DateTime desde}) {
    if (!cuando.isAfter(desde)) {
      throw VencimientoEnElPasado(
        'El vencimiento $cuando no es posterior a $desde, así que la cotización nacería '
        'sin vigencia.',
      );
    }
    return Vencimiento._(cuando);
  }

  /// El vencimiento que ya estaba guardado, sin validar.
  factory Vencimiento.leido(DateTime cuando) => Vencimiento._(cuando);

  /// Si a las [momento] la cotización ya perdió su vigencia.
  bool vencidoA(DateTime momento) => momento.isAfter(cuando);
}
