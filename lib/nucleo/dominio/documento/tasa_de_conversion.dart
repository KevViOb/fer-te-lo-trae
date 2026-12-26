/// Cuántas de las cotizaciones de un período terminaron en venta.
final class TasaDeConversion {
  /// Las tres aserciones custodian lo mismo desde tres lados, y ninguna protege de nada de lo que
  /// hoy existe.
  const TasaDeConversion({required this.entregadas, required this.convertidas})
      : assert(entregadas >= 0, 'No se pueden entregar menos de cero cotizaciones'),
        assert(convertidas >= 0, 'No se pueden convertir menos de cero cotizaciones'),
        assert(
          convertidas <= entregadas,
          'La cohorte cuenta las convertidas dentro de las entregadas: el numerador no puede '
          'superar al denominador',
        );

  /// Cuántas cotizaciones se entregaron dentro del período.
  final int entregadas;

  /// Cuántas de [entregadas] terminaron convertidas en factura, se hayan convertido cuando se hayan
  /// convertido.
  final int convertidas;

  /// Qué proporción cerró, en puntos enteros de 0 a 100.
  int get porcentaje =>
      entregadas == 0 ? 0 : (convertidas * 200 + entregadas) ~/ (entregadas * 2);
}
