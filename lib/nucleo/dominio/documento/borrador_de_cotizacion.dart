import 'borrador_de_documento.dart';
import 'vencimiento.dart';

/// La cotización que se está armando en pantalla, antes de que exista.
class BorradorDeCotizacion extends BorradorDeDocumento {
  BorradorDeCotizacion({required this.venceEl});

  /// Hasta cuándo se respeta el precio.
  Vencimiento venceEl;
}
