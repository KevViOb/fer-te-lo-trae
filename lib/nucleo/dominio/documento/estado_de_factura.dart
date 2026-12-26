/// En qué situación está una factura.
enum EstadoDeFactura {
  emitida('EMITIDA'),

  /// No queda deuda.
  pagada('PAGADA'),

  /// Quedó saldo pendiente, y hay una cuenta por cobrar que lo dice.
  fiada('FIADA'),

  /// Se registró por error y se anuló, sin borrarse.
  anulada('ANULADA');

  const EstadoDeFactura(this.clave);

  /// Cómo se guarda.
  final String clave;

  /// Si una factura en este estado entra en lo vendido, lo recibido y lo más vendido.
  bool get cuentaComoVenta => switch (this) {
        emitida || pagada || fiada => true,
        anulada => false,
      };

  /// Falla con la clave adentro del mensaje, igual que `SerieDeNumeracion.desdeClave`.
  static EstadoDeFactura desdeClave(String clave) => EstadoDeFactura.values.firstWhere(
        (EstadoDeFactura e) => e.clave == clave,
        orElse: () => throw ArgumentError.value(
          clave,
          'clave',
          'No hay ningún estado de factura con esa clave',
        ),
      );
}
