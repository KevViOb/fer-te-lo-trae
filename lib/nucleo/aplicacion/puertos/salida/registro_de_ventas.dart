import '../../../dominio/caja/periodo.dart';
import '../../../dominio/caja/venta_exportada.dart';

/// Las ventas de un período, con todo lo que lleva una fila del archivo.
abstract interface class RegistroDeVentas {
  /// Las facturas cuyo día contable cae en [periodo], anuladas incluidas, ordenadas por día y
  /// número.
  Future<List<VentaExportada>> del(Periodo periodo);
}
