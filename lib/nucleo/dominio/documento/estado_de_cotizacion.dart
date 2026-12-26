/// En qué situación está una cotización.
enum EstadoDeCotizacion {
  /// Emitida y todavía sin convertir.
  vigente('VIGENTE'),

  /// Ya se convirtió en venta.
  convertida('CONVERTIDA');

  const EstadoDeCotizacion(this.clave);

  /// Cómo se guarda.
  final String clave;

  /// Falla con la clave adentro del mensaje, igual que `SerieDeNumeracion.desdeClave` y
  /// `EstadoDeFactura.desdeClave`.
  static EstadoDeCotizacion desdeClave(String clave) =>
      EstadoDeCotizacion.values.firstWhere(
        (EstadoDeCotizacion e) => e.clave == clave,
        orElse: () => throw ArgumentError.value(
          clave,
          'clave',
          'No hay ningún estado de cotización con esa clave',
        ),
      );
}
