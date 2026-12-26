/// En qué situación está una cuenta por cobrar.
enum EstadoDeCuenta {
  /// Hay saldo pendiente.
  abierta('ABIERTA'),

  /// Ya no se debe nada por esta factura.
  saldada('SALDADA'),

  /// La factura de la que cuelga se anuló.
  anulada('ANULADA');

  const EstadoDeCuenta(this.clave);

  /// Cómo se guarda.
  final String clave;

  /// Si los abonos de una cuenta en este estado cuentan como dinero recibido.
  bool get cuentanSusAbonos => switch (this) {
        abierta || saldada => true,
        anulada => false,
      };

  /// Falla con la clave adentro del mensaje, igual que `EstadoDeFactura.desdeClave`.
  static EstadoDeCuenta desdeClave(String clave) => EstadoDeCuenta.values.firstWhere(
        (EstadoDeCuenta e) => e.clave == clave,
        orElse: () => throw ArgumentError.value(
          clave,
          'clave',
          'No hay ningún estado de cuenta con esa clave',
        ),
      );
}
