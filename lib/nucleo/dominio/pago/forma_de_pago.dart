/// Con qué se pagó, tal como el cierre de caja lo va a tener que agrupar.
enum FormaDePago {
  efectivo('EFECTIVO', 'Efectivo'),
  sinpe('SINPE', 'SINPE Móvil'),
  transferencia('TRANSFERENCIA', 'Transferencia');

  const FormaDePago(this.clave, this.etiqueta);

  /// Cómo se guarda.
  final String clave;

  /// Cómo se lee en pantalla y en el papel.
  final String etiqueta;

  /// Falla con la clave adentro del mensaje, igual que `EstadoDeFactura.desdeClave`.
  static FormaDePago desdeClave(String clave) => FormaDePago.values.firstWhere(
        (FormaDePago f) => f.clave == clave,
        orElse: () => throw ArgumentError.value(
          clave,
          'clave',
          'No hay ninguna forma de pago con esa clave',
        ),
      );
}

/// Por dónde entró un pago que no es efectivo.
enum CanalElectronico {
  sinpe(FormaDePago.sinpe),
  transferencia(FormaDePago.transferencia);

  const CanalElectronico(this.forma);

  final FormaDePago forma;
}
