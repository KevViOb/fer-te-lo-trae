/// Las dos cuentas de números que lleva cada equipo, cada una dentro del mismo tramo.
enum SerieDeNumeracion {
  facturas('F', 'factura'),
  cotizaciones('C', 'cotizacion');

  const SerieDeNumeracion(this.prefijo, this.clave);

  /// La letra con la que se presenta el número.
  final String prefijo;

  /// Cómo se guarda esta serie en la base.
  final String clave;

  /// Falla con la clave adentro del mensaje.
  static SerieDeNumeracion desdeClave(String clave) => SerieDeNumeracion.values.firstWhere(
        (SerieDeNumeracion s) => s.clave == clave,
        orElse: () => throw ArgumentError.value(
          clave,
          'clave',
          'No corresponde a ninguna serie de numeración conocida',
        ),
      );
}
