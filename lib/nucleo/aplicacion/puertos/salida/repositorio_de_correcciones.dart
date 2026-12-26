import '../../../dominio/credito/cuenta_por_cobrar.dart';
import '../../../dominio/documento/factura.dart';
import 'transacciones.dart';

/// Escribir sobre una factura ya emitida lo que se corrigió.
abstract interface class RepositorioDeCorrecciones {
  /// Reemplaza el contenido de [leida] por el de [corregida], dentro de la transacción de [uow] y
  /// solo si la factura sigue como se leyó.
  Future<void> corregir({
    required Factura leida,
    required Factura corregida,
    required ({CuentaPorCobrar leida, CuentaPorCobrar corregida})? cuenta,
    required UnidadDeTrabajo uow,
  });
}
