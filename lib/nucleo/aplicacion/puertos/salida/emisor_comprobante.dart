import '../../../dominio/documento/factura.dart';

/// Da por emitido un comprobante.
abstract interface class EmisorComprobante {
  /// Registra que [factura] quedó emitida.
  Future<void> darPorEmitida(Factura factura);
}
