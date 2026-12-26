import '../../../nucleo/aplicacion/puertos/salida/emisor_comprobante.dart';
import '../../../nucleo/dominio/documento/factura.dart';

/// El emisor que este negocio usa.
class EmisorInterno implements EmisorComprobante {
  const EmisorInterno();

  @override
  Future<void> darPorEmitida(Factura factura) async {
  }
}
