import '../../../dominio/credito/abono.dart';
import '../../../dominio/credito/cuenta_de_la_deuda.dart';
import '../../../dominio/credito/deuda_de_cliente.dart';
import '../../../dominio/credito/cuenta_por_cobrar.dart';
import '../../../dominio/valor/colones.dart';
import 'transacciones.dart';

/// La cuenta ya no está como estaba cuando se leyó.
class CuentaQueCambio implements Exception {
  const CuentaQueCambio(this.cuentaId);

  final String cuentaId;

  @override
  String toString() =>
      'CuentaQueCambio: la cuenta $cuentaId cambió entre la lectura y la escritura';
}

/// Dónde viven las deudas que dejaron las ventas fiadas.
abstract interface class RepositorioCuentasPorCobrar {
  /// Deja anulada la cuenta de una factura que se anula, en la transacción de la anulación.
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow);

  /// Abre la cuenta dentro de la transacción de [uow].
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow);

  /// Cuánto debe hoy el cliente [clienteId], sumando solo sus cuentas abiertas.
  Future<Colones> saldoDe(String clienteId);

  /// La cuenta que dejó la factura [documentoId], o nulo si esa venta no se fió.
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId);

  /// Los abonos de la factura [documentoId], del más viejo al más nuevo y también si ya se saldó.
  Future<List<Abono>> abonosDe(String documentoId);

  /// Registra [abono] y deja la cuenta como quedó, en la misma transacción.
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow);

  /// Todos los clientes con deuda abierta, del que más debe al que menos.
  Future<List<DeudaDeCliente>> quienesDeben();

  /// Las facturas que componen la deuda de [clienteId], con sus abonos.
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId);
}
