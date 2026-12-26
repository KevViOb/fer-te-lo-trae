import '../cliente/codigo_cliente.dart';
import '../valor/colones.dart';

/// Lo que un cliente debe en total, para la lista de deudores.
final class DeudaDeCliente {
  const DeudaDeCliente({
    required this.clienteId,
    required this.codigo,
    required this.nombre,
    required this.saldo,
    required this.cuentas,
  });

  final String clienteId;

  final CodigoCliente codigo;

  final String nombre;

  /// La suma de sus cuentas abiertas.
  final Colones saldo;

  /// Cuántas facturas componen esa deuda, no cuántos abonos hizo.
  final int cuentas;
}
