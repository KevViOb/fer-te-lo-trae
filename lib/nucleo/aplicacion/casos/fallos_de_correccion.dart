/// Por qué no se puede tocar una factura ya emitida.
library;

/// No hay ninguna factura con ese identificador.
class FacturaNoEncontrada implements Exception {
  const FacturaNoEncontrada(this.facturaId);

  final String facturaId;

  @override
  String toString() => 'FacturaNoEncontrada: no hay ninguna factura con el identificador $facturaId';
}

/// La factura ya estaba anulada.
class FacturaYaAnulada implements Exception {
  const FacturaYaAnulada(this.facturaId);

  final String facturaId;

  @override
  String toString() => 'FacturaYaAnulada: la factura $facturaId ya estaba anulada';
}
